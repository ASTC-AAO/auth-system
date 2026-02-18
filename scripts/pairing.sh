#!/bin/bash
# Auth System - Pareamento de Dispositivos/Canais
# Permite conectar múltiplos canais a uma mesma conta
# VERSÃO SEGURA - Com proteção contra SQL Injection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
CONFIG_DIR="${SCRIPT_DIR}/config"
DB_FILE="${DATA_DIR}/users.db"

# Importar funções de segurança
source "${SCRIPT_DIR}/scripts/security.sh"

# ============================================
# GERAÇÃO DE CÓDIGO DE PAREAMENTO
# ============================================

# Gerar código de pareamento
pairing_generate() {
    local user_id="${1:-}"
    local new_channel="${2:-}"
    
    if [[ -z "${user_id}" || -z "${new_channel}" ]]; then
        echo '{"success": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_user_id=$(escape_id "${user_id}")
    local safe_new_channel=$(escape_sql "${new_channel}")
    
    # Verificar se usuário existe e não é guest
    local user_data
    user_data=$(sqlite3 "${DB_FILE}" "SELECT role, status FROM users WHERE id = '${safe_user_id}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${user_data}" ]]; then
        echo '{"success": false, "error": "user_not_found"}'
        return 1
    fi
    
    local user_role=$(echo "${user_data}" | cut -d'|' -f1)
    
    if [[ "${user_role}" == "guest" ]]; then
        echo '{"success": false, "error": "guests_cannot_pair_devices"}'
        return 1
    fi
    
    # Verificar se canal já está conectado a outro usuário
    local existing
    existing=$(sqlite3 "${DB_FILE}" "SELECT user_id FROM identities WHERE channel = '${safe_new_channel}' AND verified = 1 LIMIT 1;" 2>/dev/null)
    
    if [[ -n "${existing}" && "${existing}" != "${safe_user_id}" ]]; then
        echo '{"success": false, "error": "channel_already_linked_to_different_user"}'
        return 1
    fi
    
    # Carregar configurações de pareamento
    local code_length=$(jq -r '.pairing.code_length // 6' "${CONFIG_DIR}/default.json")
    local expiration_minutes=$(jq -r '.pairing.expiration_minutes // 15' "${CONFIG_DIR}/default.json")
    
    # Validar code_length
    if [[ ! "${code_length}" =~ ^[0-9]+$ ]] || [[ ${code_length} -lt 4 ]] || [[ ${code_length} -gt 10 ]]; then
        code_length=6
    fi
    
    # Gerar código numérico seguro usando openssl
    local code=$(openssl rand -hex 4 | od -An -tu8 | tr -d ' ' | head -c ${code_length})
    
    # Calcular expiração
    local expires_at=$(date -u -d "+${expiration_minutes} minutes" +"%Y-%m-%d %H:%M:%S")
    
    # Invalidar códigos anteriores do mesmo usuário para mesmo canal (com transação)
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        UPDATE pairing_codes SET used = 1 WHERE user_id = '${safe_user_id}' AND channel = '${safe_new_channel}' AND used = 0;
        INSERT INTO pairing_codes (code, user_id, channel, expires_at) VALUES ('${code}', '${safe_user_id}', '${safe_new_channel}', '${expires_at}');
        COMMIT;"
    
    echo "{\"success\": true, \"code\": \"${code}\", \"expires_in_minutes\": ${expiration_minutes}}"
}

# ============================================
# VALIDAÇÃO DE CÓDIGO
# ============================================

# Validar código de pareamento
pairing_validate() {
    local code="${1:-}"
    local channel="${2:-}"
    local channel_user_id="${3:-}"
    
    if [[ -z "${code}" || -z "${channel}" || -z "${channel_user_id}" ]]; then
        echo '{"success": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar todos os inputs
    local safe_code=$(escape_sql "${code}")
    local safe_channel=$(escape_sql "${channel}")
    local safe_channel_user_id=$(escape_sql "${channel_user_id}")
    
    # Validar formato do código (apenas números/letras)
    if [[ ! "${safe_code}" =~ ^[a-zA-Z0-9]+$ ]]; then
        echo '{"success": false, "error": "invalid_code_format"}'
        return 1
    fi
    
    # Buscar código
    local code_data
    code_data=$(sqlite3 "${DB_FILE}" "SELECT user_id, channel, expires_at, used, attempts 
        FROM pairing_codes WHERE code = '${safe_code}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${code_data}" ]]; then
        echo '{"success": false, "error": "invalid_code"}'
        return 1
    fi
    
    local user_id=$(echo "${code_data}" | cut -d'|' -f1)
    local target_channel=$(echo "${code_data}" | cut -d'|' -f2)
    local expires_at=$(echo "${code_data}" | cut -d'|' -f3)
    local used=$(echo "${code_data}" | cut -d'|' -f4)
    local attempts=$(echo "${code_data}" | cut -d'|' -f5)
    
    # Verificar se já foi usado
    if [[ "${used}" == "1" ]]; then
        echo '{"success": false, "error": "code_already_used"}'
        return 1
    fi
    
    # Verificar expiração
    local now=$(date -u +"%Y-%m-%d %H:%M:%S")
    if [[ "${expires_at}" < "${now}" ]]; then
        echo '{"success": false, "error": "code_expired"}'
        return 1
    fi
    
    # Verificar tentativas máximas
    local max_attempts=$(jq -r '.pairing.max_attempts // 3' "${CONFIG_DIR}/default.json")
    if [[ ${attempts} -ge ${max_attempts} ]]; then
        echo '{"success": false, "error": "max_attempts_exceeded"}'
        return 1
    fi
    
    # Verificar se canal confere
    if [[ "${target_channel}" != "${safe_channel}" ]]; then
        # Incrementar tentativas
        sqlite3 "${DB_FILE}" "UPDATE pairing_codes SET attempts = attempts + 1 WHERE code = '${safe_code}';"
        echo '{"success": false, "error": "channel_mismatch"}'
        return 1
    fi
    
    # Verificar se channel_user_id já está vinculado a outro usuário
    local existing_user
    existing_user=$(sqlite3 "${DB_FILE}" "SELECT user_id FROM identities WHERE channel = '${safe_channel}' AND channel_user_id = '${safe_channel_user_id}' AND verified = 1 LIMIT 1;" 2>/dev/null)
    
    if [[ -n "${existing_user}" && "${existing_user}" != "${user_id}" ]]; then
        echo '{"success": false, "error": "identity_already_linked_to_different_user"}'
        return 1
    fi
    
    # Sucesso! Vincular identidade com transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        DELETE FROM identities WHERE channel = '${safe_channel}' AND channel_user_id = '${safe_channel_user_id}';
        INSERT INTO identities (user_id, channel, channel_user_id, is_primary, verified) 
        VALUES ('${user_id}', '${safe_channel}', '${safe_channel_user_id}', 0, 1);
        UPDATE pairing_codes SET used = 1 WHERE code = '${safe_code}';
        COMMIT;"
    
    # Log de auditoria com dados mascarados
    local masked_user=$(mask_sensitive "${user_id}" "id")
    local masked_channel_user=$(mask_sensitive "${channel_user_id}" "id")
    echo "$(date -Iseconds) | DEVICE_PAIRED | ${masked_user} | ${safe_channel}:${masked_channel_user}" >> "${DATA_DIR}/audit.log"
    
    # Obter nome do usuário
    local user_name
    user_name=$(sqlite3 "${DB_FILE}" "SELECT name FROM users WHERE id = '${user_id}' LIMIT 1;" 2>/dev/null)
    
    echo "{\"success\": true, \"user_id\": \"${user_id}\", \"user_name\": \"${user_name}\"}"
}

# ============================================
# GERENCIAMENTO DE DISPOSITIVOS
# ============================================

# Listar dispositivos/identidades de um usuário
pairing_list_devices() {
    local user_id="${1:-}"
    local safe_user_id=$(escape_id "${user_id}")
    
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object(
        'id', id,
        'channel', channel,
        'channel_user_id', channel_user_id,
        'is_primary', is_primary,
        'verified', verified,
        'created_at', created_at
    )) FROM identities WHERE user_id = '${safe_user_id}';" 2>/dev/null || echo '[]'
}

# Remover dispositivo/identidade
pairing_remove_device() {
    local actor_id="${1:-}"
    local identity_id="${2:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_identity_id=$(escape_id "${identity_id}")
    
    # Verificar se identity pertence ao actor (ou se actor é admin+)
    local identity_data
    identity_data=$(sqlite3 "${DB_FILE}" "SELECT i.user_id, i.is_primary, i.channel 
        FROM identities i WHERE i.id = '${safe_identity_id}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${identity_data}" ]]; then
        echo '{"success": false, "error": "identity_not_found"}'
        return 1
    fi
    
    local target_user_id=$(echo "${identity_data}" | cut -d'|' -f1)
    local is_primary=$(echo "${identity_data}" | cut -d'|' -f2)
    local channel=$(echo "${identity_data}" | cut -d'|' -f3)
    
    # Verificar permissão
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ "${safe_actor}" != "${target_user_id}" && ${actor_level} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    # Não permitir remover identidade primária
    if [[ "${is_primary}" == "1" ]]; then
        echo '{"success": false, "error": "cannot_remove_primary_identity"}'
        return 1
    fi
    
    # Remover
    sqlite3 "${DB_FILE}" "DELETE FROM identities WHERE id = '${safe_identity_id}';"
    
    # Log mascarado
    local masked_actor=$(mask_sensitive "${actor_id}" "id")
    local safe_channel=$(escape_sql "${channel}")
    echo "$(date -Iseconds) | DEVICE_REMOVED | ${masked_actor} | ${safe_identity_id} | ${safe_channel}" >> "${DATA_DIR}/audit.log"
    
    echo '{"success": true}'
}

# Definir identidade primária
pairing_set_primary() {
    local user_id="${1:-}"
    local identity_id="${2:-}"
    
    # Sanitizar inputs
    local safe_user_id=$(escape_id "${user_id}")
    local safe_identity_id=$(escape_id "${identity_id}")
    
    # Verificar se identity pertence ao usuário
    local exists
    exists=$(sqlite3 "${DB_FILE}" "SELECT 1 FROM identities WHERE id = '${safe_identity_id}' AND user_id = '${safe_user_id}' AND verified = 1 LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${exists}" ]]; then
        echo '{"success": false, "error": "identity_not_found_or_not_verified"}'
        return 1
    fi
    
    # Usar transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        UPDATE identities SET is_primary = 0 WHERE user_id = '${safe_user_id}';
        UPDATE identities SET is_primary = 1 WHERE id = '${safe_identity_id}';
        COMMIT;"
    
    echo '{"success": true}'
}

# ============================================
# CLI
# ============================================

case "${1:-}" in
    generate)
        pairing_generate "${2}" "${3}"
        ;;
    validate)
        pairing_validate "${2}" "${3}" "${4}"
        ;;
    list-devices)
        pairing_list_devices "${2}"
        ;;
    remove-device)
        pairing_remove_device "${2}" "${3}"
        ;;
    set-primary)
        pairing_set_primary "${2}" "${3}"
        ;;
    *)
        echo "Uso: $0 {generate|validate|list-devices|remove-device|set-primary}"
        echo ""
        echo "Comandos:"
        echo "  generate <user_id> <new_channel>  - Gerar código de pareamento"
        echo "  validate <code> <channel> <channel_user_id> - Validar código"
        echo "  list-devices <user_id>             - Listar dispositivos"
        echo "  remove-device <actor_id> <identity_id> - Remover dispositivo"
        echo "  set-primary <user_id> <identity_id>    - Definir primário"
        exit 1
        ;;
esac
