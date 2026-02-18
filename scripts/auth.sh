#!/bin/bash
# Auth System - Core de Autenticação
# Gerencia autenticação, registro e sessões de usuários
# VERSÃO SEGURA - Com proteção contra SQL Injection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
CONFIG_DIR="${SCRIPT_DIR}/config"
DB_FILE="${DATA_DIR}/users.db"

# Importar funções de segurança
source "${SCRIPT_DIR}/scripts/security.sh"

# Importar funções de auditoria (se não estiverem definidas)
if ! type audit_log >/dev/null 2>&1; then
    AUDIT_SCRIPT="${SCRIPT_DIR}/scripts/audit.sh"
    if [[ -f "${AUDIT_SCRIPT}" ]]; then
        source "${AUDIT_SCRIPT}"
    fi
fi

# ============================================
# FUNÇÕES DE AUTENTICAÇÃO
# ============================================

# Verificar se usuário está autenticado
auth_check() {
    local channel="${1:-}"
    local channel_user_id="${2:-}"
    
    if [[ -z "${channel}" || -z "${channel_user_id}" ]]; then
        echo '{"authenticated": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_channel=$(escape_sql "${channel}")
    local safe_user_id=$(escape_sql "${channel_user_id}")
    
    local result
    result=$(sqlite3 "${DB_FILE}" "SELECT json_object(
        'authenticated', CASE WHEN i.verified = 1 THEN 1 ELSE 0 END,
        'user_id', u.id,
        'name', u.name,
        'level', u.level,
        'role', u.role,
        'status', u.status
    ) FROM identities i 
    JOIN users u ON i.user_id = u.id 
    WHERE i.channel = '${safe_channel}' AND i.channel_user_id = '${safe_user_id}'
    LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${result}" || "${result}" == "null" ]]; then
        # Usuário não encontrado - tratar como guest
        echo '{"authenticated": false, "role": "guest", "level": 0}'
        return 0
    fi
    
    echo "${result}"
}

# Obter ou criar usuário guest
auth_get_or_create_guest() {
    local channel="${1:-}"
    local channel_user_id="${2:-}"
    
    # Sanitizar inputs
    local safe_channel=$(escape_sql "${channel}")
    local safe_user_id=$(escape_sql "${channel_user_id}")
    
    # Verificar se já existe
    local existing
    existing=$(sqlite3 "${DB_FILE}" "SELECT user_id FROM identities 
        WHERE channel = '${safe_channel}' AND channel_user_id = '${safe_user_id}' 
        LIMIT 1;" 2>/dev/null)
    
    if [[ -n "${existing}" ]]; then
        echo "${existing}"
        return 0
    fi
    
    # Criar novo usuário guest com ID seguro
    local guest_id="guest_$(openssl rand -hex 8)"
    local safe_guest_name=$(escape_sql "Guest_${channel_user_id}")
    
    # Usar transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        INSERT INTO users (id, name, level, role, status) 
        VALUES ('${guest_id}', '${safe_guest_name}', 0, 'guest', 'active');
        INSERT INTO identities (user_id, channel, channel_user_id, is_primary, verified) 
        VALUES ('${guest_id}', '${safe_channel}', '${safe_user_id}', 1, 0);
        COMMIT;"
    
    echo "${guest_id}"
}

# Iniciar processo de registro
auth_start_registration() {
    local channel="${1:-}"
    local channel_user_id="${2:-}"
    local data="${3:-}"
    
    # Validar parâmetros
    if [[ -z "${channel}" || -z "${channel_user_id}" ]]; then
        echo '{"success": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_channel=$(escape_sql "${channel}")
    local safe_user_id=$(escape_sql "${channel_user_id}")
    local safe_data=$(escape_sql "${data}")
    
    # Verificar se já está registrado
    local existing
    existing=$(sqlite3 "${DB_FILE}" "SELECT u.role FROM identities i 
        JOIN users u ON i.user_id = u.id 
        WHERE i.channel = '${safe_channel}' AND i.channel_user_id = '${safe_user_id}'
        LIMIT 1;" 2>/dev/null)
    
    if [[ -n "${existing}" && "${existing}" != "guest" ]]; then
        echo '{"success": false, "error": "already_registered"}'
        return 1
    fi
    
    # Gerar ID de registro pendente
    local reg_id="reg_$(openssl rand -hex 8)"
    
    # Salvar registro pendente
    sqlite3 "${DB_FILE}" "INSERT INTO pending_registrations (id, channel, channel_user_id, data, status) 
        VALUES ('${reg_id}', '${safe_channel}', '${safe_user_id}', '${safe_data}', 'pending');"
    
    # Log de auditoria com dados mascarados
    local masked_user=$(mask_sensitive "${channel_user_id}" "id")
    audit_log "registration_started" "${masked_user}" "guest" "${reg_id}" "registration" "{}"
    
    echo "{\"success\": true, \"registration_id\": \"${reg_id}\"}"
}

# Aprovar registro (admin/owner)
auth_approve_registration() {
    local actor_id="${1:-}"
    local reg_id="${2:-}"
    local role="${3:-member}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_sql "${actor_id}")
    local safe_reg_id=$(escape_sql "${reg_id}")
    local safe_role=$(escape_role_name "${role}")
    
    # Verificar permissão do actor
    local actor_level
    actor_level=$(get_user_level "${safe_actor}")
    
    if [[ ${actor_level:-0} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    # Buscar registro pendente
    local reg_data
    reg_data=$(sqlite3 "${DB_FILE}" "SELECT channel, channel_user_id, data FROM pending_registrations 
        WHERE id = '${safe_reg_id}' AND status = 'pending' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${reg_data}" ]]; then
        echo '{"success": false, "error": "registration_not_found"}'
        return 1
    fi
    
    local reg_channel=$(echo "${reg_data}" | cut -d'|' -f1)
    local reg_user_id=$(echo "${reg_data}" | cut -d'|' -f2)
    local reg_fields=$(echo "${reg_data}" | cut -d'|' -f3)
    
    # Sanitizar dados do registro
    local safe_reg_channel=$(escape_sql "${reg_channel}")
    local safe_reg_user_id=$(escape_sql "${reg_user_id}")
    local safe_reg_fields=$(escape_sql "${reg_fields}")
    
    # Criar usuário com ID seguro
    local user_id="user_$(openssl rand -hex 8)"
    local user_name=$(echo "${reg_fields}" | jq -r '.name // "User"' 2>/dev/null || echo "User")
    local safe_user_name=$(escape_sql "${user_name}")
    
    local role_level
    role_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM roles WHERE name = '${safe_role}' LIMIT 1;" 2>/dev/null)
    role_level=${role_level:-10}
    
    # Usar transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        INSERT INTO users (id, name, level, role, status, metadata) 
        VALUES ('${user_id}', '${safe_user_name}', ${role_level}, '${safe_role}', 'active', '${safe_reg_fields}');
        INSERT INTO identities (user_id, channel, channel_user_id, is_primary, verified) 
        VALUES ('${user_id}', '${safe_reg_channel}', '${safe_reg_user_id}', 1, 1);
        UPDATE pending_registrations SET status = 'approved' WHERE id = '${safe_reg_id}';
        COMMIT;"
    
    # Log de auditoria com dados mascarados
    local masked_actor=$(mask_sensitive "${actor_id}" "id")
    audit_log "registration_approved" "${masked_actor}" "$(get_user_role "${safe_actor}")" "${user_id}" "user" "{\"role\": \"${safe_role}\"}"
    
    echo "{\"success\": true, \"user_id\": \"${user_id}\"}"
}

# Rejeitar registro
auth_reject_registration() {
    local actor_id="${1:-}"
    local reg_id="${2:-}"
    local reason="${3:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_sql "${actor_id}")
    local safe_reg_id=$(escape_sql "${reg_id}")
    local safe_reason=$(escape_sql "${reason}")
    
    # Verificar permissão
    local actor_level
    actor_level=$(get_user_level "${safe_actor}")
    
    if [[ ${actor_level:-0} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    sqlite3 "${DB_FILE}" "UPDATE pending_registrations SET status = 'rejected' WHERE id = '${safe_reg_id}';"
    
    local masked_actor=$(mask_sensitive "${actor_id}" "id")
    audit_log "registration_rejected" "${masked_actor}" "$(get_user_role "${safe_actor}")" "${safe_reg_id}" "registration" "{\"reason\": \"${safe_reason}\"}"
    
    echo '{"success": true}'
}

# ============================================
# FUNÇÕES AUXILIARES
# ============================================

get_user_level() {
    local user_id="${1:-}"
    local safe_user_id=$(escape_sql "${user_id}")
    sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_user_id}' LIMIT 1;" 2>/dev/null || echo "0"
}

get_user_role() {
    local user_id="${1:-}"
    local safe_user_id=$(escape_sql "${user_id}")
    sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' LIMIT 1;" 2>/dev/null || echo "guest"
}

get_user_id_by_channel() {
    local channel="${1:-}"
    local channel_user_id="${2:-}"
    local safe_channel=$(escape_sql "${channel}")
    local safe_user_id=$(escape_sql "${channel_user_id}")
    sqlite3 "${DB_FILE}" "SELECT user_id FROM identities 
        WHERE channel = '${safe_channel}' AND channel_user_id = '${safe_user_id}' 
        LIMIT 1;" 2>/dev/null
}

get_guest_behavior_prompt() {
    sqlite3 "${DB_FILE}" "SELECT value FROM settings WHERE key = 'guest_behavior_prompt' LIMIT 1;" 2>/dev/null || \
    echo "Você é um assistente para usuários não registrados. Seja útil mas limitado."
}

# ============================================
# RATE LIMITING
# ============================================

check_rate_limit() {
    local user_id="${1:-}"
    local channel="${2:-}"
    
    # Sanitizar inputs
    local safe_user_id=$(escape_sql "${user_id}")
    local safe_channel=$(escape_sql "${channel}")
    
    local limits
    limits=$(sqlite3 "${DB_FILE}" "SELECT minute_count, hour_count, minute_reset, hour_reset 
        FROM rate_limits WHERE user_id = '${safe_user_id}' AND channel = '${safe_channel}' LIMIT 1;" 2>/dev/null)
    
    local now=$(date -u +"%Y-%m-%d %H:%M:%S")
    local minute_start=$(date -u -d "$(date -u +"%Y-%m-%d %H:%M"):00" +"%Y-%m-%d %H:%M:%S")
    local hour_start=$(date -u -d "$(date -u +"%Y-%m-%d %H"):00:00" +"%Y-%m-%d %H:%M:%S")
    
    if [[ -z "${limits}" ]]; then
        # Criar entrada
        sqlite3 "${DB_FILE}" "INSERT OR REPLACE INTO rate_limits (user_id, channel, minute_count, hour_count, minute_reset, hour_reset) 
            VALUES ('${safe_user_id}', '${safe_channel}', 0, 0, '${minute_start}', '${hour_start}');"
        echo '{"allowed": true, "minute_remaining": 3, "hour_remaining": 20}'
        return 0
    fi
    
    local minute_count=$(echo "${limits}" | cut -d'|' -f1)
    local hour_count=$(echo "${limits}" | cut -d'|' -f2)
    local minute_reset=$(echo "${limits}" | cut -d'|' -f3)
    local hour_reset=$(echo "${limits}" | cut -d'|' -f4)
    
    # Reset contadores se necessário
    if [[ "${minute_reset}" < "${now}" ]]; then
        minute_count=0
        minute_reset="${minute_start}"
    fi
    
    if [[ "${hour_reset}" < "${now}" ]]; then
        hour_count=0
        hour_reset="${hour_start}"
    fi
    
    # Obter limites do cargo
    local role=$(get_user_role "${safe_user_id}")
    local safe_role=$(escape_sql "${role}")
    local role_limits
    role_limits=$(cat "${CONFIG_DIR}/default.json" | jq -r ".rate_limits.${safe_role} // .rate_limits.guest")
    
    local max_minute=$(echo "${role_limits}" | jq -r '.messages_per_minute // 3')
    local max_hour=$(echo "${role_limits}" | jq -r '.messages_per_hour // 20')
    
    # -1 significa ilimitado
    if [[ "${max_minute}" == "-1" && "${max_hour}" == "-1" ]]; then
        echo '{"allowed": true, "unlimited": true}'
        return 0
    fi
    
    if [[ ${minute_count} -ge ${max_minute} || ${hour_count} -ge ${max_hour} ]]; then
        echo "{\"allowed\": false, \"error\": \"rate_limit_exceeded\", \"minute_remaining\": $((max_minute - minute_count)), \"hour_remaining\": $((max_hour - hour_count))}"
        return 1
    fi
    
    # Incrementar contadores
    sqlite3 "${DB_FILE}" "UPDATE rate_limits SET minute_count = minute_count + 1, hour_count = hour_count + 1 
        WHERE user_id = '${safe_user_id}' AND channel = '${safe_channel}';"
    
    echo "{\"allowed\": true, \"minute_remaining\": $((max_minute - minute_count - 1)), \"hour_remaining\": $((max_hour - hour_count - 1))}"
}

# ============================================
# CLI
# ============================================

case "${1:-}" in
    check)
        auth_check "${2}" "${3}"
        ;;
    register)
        auth_start_registration "${2}" "${3}" "${4:-}"
        ;;
    approve)
        auth_approve_registration "${2}" "${3}" "${4:-member}"
        ;;
    reject)
        auth_reject_registration "${2}" "${3}" "${4:-}"
        ;;
    get-user)
        get_user_id_by_channel "${2}" "${3}"
        ;;
    level)
        get_user_level "${2}"
        ;;
    role)
        get_user_role "${2}"
        ;;
    rate-limit)
        check_rate_limit "${2}" "${3}"
        ;;
    guest-prompt)
        get_guest_behavior_prompt
        ;;
    *)
        echo "Uso: $0 {check|register|approve|reject|get-user|level|role|rate-limit|guest-prompt}"
        exit 1
        ;;
esac
