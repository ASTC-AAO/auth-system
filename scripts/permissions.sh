#!/bin/bash
# Auth System - Sistema de Permissões
# Gerencia verificação e concessão de permissões
# VERSÃO SEGURA - Com proteção contra SQL Injection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
DB_FILE="${DATA_DIR}/users.db"

# Importar funções de segurança
source "${SCRIPT_DIR}/scripts/security.sh"

# ============================================
# VERIFICAÇÃO DE PERMISSÕES
# ============================================

# Verificar se usuário tem permissão específica
permission_check() {
    local user_id="${1:-}"
    local permission="${2:-}"
    
    if [[ -z "${user_id}" || -z "${permission}" ]]; then
        echo '{"has_permission": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_user_id=$(escape_id "${user_id}")
    local safe_permission=$(escape_sql "${permission}")
    
    # Obter cargo e nível do usuário
    local user_data
    user_data=$(sqlite3 "${DB_FILE}" "SELECT role, level FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${user_data}" ]]; then
        echo '{"has_permission": false, "error": "user_not_found"}'
        return 1
    fi
    
    local role=$(echo "${user_data}" | cut -d'|' -f1)
    local level=$(echo "${user_data}" | cut -d'|' -f2)
    
    # Owner tem todas as permissões
    if [[ "${role}" == "owner" || ${level} -ge 100 ]]; then
        echo '{"has_permission": true, "reason": "owner"}'
        return 0
    fi
    
    local safe_role=$(escape_sql "${role}")
    
    # Obter permissões do cargo
    local permissions
    permissions=$(sqlite3 "${DB_FILE}" "SELECT permissions FROM roles WHERE name = '${safe_role}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${permissions}" ]]; then
        echo '{"has_permission": false, "error": "role_not_found"}'
        return 1
    fi
    
    # Verificar se tem permissão curinga (*)
    if echo "${permissions}" | jq -e 'index("*")' >/dev/null 2>&1; then
        echo '{"has_permission": true, "reason": "wildcard"}'
        return 0
    fi
    
    # Verificar permissão específica
    if echo "${permissions}" | jq -e "index(\"${safe_permission}\")" >/dev/null 2>&1; then
        echo "{\"has_permission\": true, \"permission\": \"${safe_permission}\"}"
        return 0
    fi
    
    echo '{"has_permission": false, "reason": "permission_denied"}'
    return 1
}

# Verificar múltiplas permissões (ANY)
permission_check_any() {
    local user_id="${1:-}"
    shift
    local permissions=("$@")
    
    for perm in "${permissions[@]}"; do
        if permission_check "${user_id}" "${perm}" | jq -e '.has_permission' >/dev/null 2>&1; then
            echo '{"has_permission": true}'
            return 0
        fi
    done
    
    echo '{"has_permission": false}'
    return 1
}

# Verificar todas as permissões (ALL)
permission_check_all() {
    local user_id="${1:-}"
    shift
    local permissions=("$@")
    
    for perm in "${permissions[@]}"; do
        if ! permission_check "${user_id}" "${perm}" | jq -e '.has_permission' >/dev/null 2>&1; then
            local safe_perm=$(escape_sql "${perm}")
            echo "{\"has_permission\": false, \"missing\": \"${safe_perm}\"}"
            return 1
        fi
    done
    
    echo '{"has_permission": true}'
    return 0
}

# ============================================
# HIERARQUIA E ESCALAÇÃO
# ============================================

# Verificar se actor pode afetar target
# Regra: actor.level > target.level (exceto owner que é inafetável)
hierarchy_check() {
    local actor_id="${1:-}"
    local target_id="${2:-}"
    local action="${3:-modify}"
    
    if [[ -z "${actor_id}" || -z "${target_id}" ]]; then
        echo '{"allowed": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_target=$(escape_id "${target_id}")
    
    # Obter dados do actor
    local actor_data
    actor_data=$(sqlite3 "${DB_FILE}" "SELECT role, level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${actor_data}" ]]; then
        echo '{"allowed": false, "error": "actor_not_found"}'
        return 1
    fi
    
    local actor_role=$(echo "${actor_data}" | cut -d'|' -f1)
    local actor_level=$(echo "${actor_data}" | cut -d'|' -f2)
    
    # Obter dados do target
    local target_data
    target_data=$(sqlite3 "${DB_FILE}" "SELECT role, level FROM users WHERE id = '${safe_target}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${target_data}" ]]; then
        echo '{"allowed": false, "error": "target_not_found"}'
        return 1
    fi
    
    local target_role=$(echo "${target_data}" | cut -d'|' -f1)
    local target_level=$(echo "${target_data}" | cut -d'|' -f2)
    
    # REGRA 1: Owner é inafetável por qualquer um (exceto ele mesmo)
    if [[ "${target_role}" == "owner" && "${safe_actor}" != "${safe_target}" ]]; then
        echo '{"allowed": false, "reason": "owner_immune"}'
        return 1
    fi
    
    # REGRA 2: Admin não pode afetar outro admin
    if [[ "${actor_role}" == "admin" && "${target_role}" == "admin" && "${safe_actor}" != "${safe_target}" ]]; then
        echo '{"allowed": false, "reason": "admin_immune_to_admin"}'
        return 1
    fi
    
    # REGRA 3: Actor precisa ter nível MAIOR que target
    if [[ ${actor_level} -le ${target_level} && "${safe_actor}" != "${safe_target}" ]]; then
        echo '{"allowed": false, "reason": "insufficient_level"}'
        return 1
    fi
    
    echo '{"allowed": true}'
    return 0
}

# ============================================
# GERENCIAMENTO DE PERMISSÕES
# ============================================

# Adicionar permissão a um cargo
permission_grant() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    local permission="${3:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role=$(escape_role_name "${role_name}")
    local safe_permission=$(escape_sql "${permission}")
    
    # Verificar se actor é owner ou admin
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    # Não permitir modificar owner
    if [[ "${safe_role}" == "owner" ]]; then
        echo '{"success": false, "error": "cannot_modify_owner_role"}'
        return 1
    fi
    
    # Obter permissões atuais
    local current_perms
    current_perms=$(sqlite3 "${DB_FILE}" "SELECT permissions FROM roles WHERE name = '${safe_role}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${current_perms}" ]]; then
        echo '{"success": false, "error": "role_not_found"}'
        return 1
    fi
    
    # Validar JSON de permissões
    if ! validate_json "${current_perms}"; then
        echo '{"success": false, "error": "invalid_permissions_json"}'
        return 1
    fi
    
    # Adicionar permissão se não existir
    local new_perms
    new_perms=$(echo "${current_perms}" | jq --arg perm "${safe_permission}" 'if index($perm) then . else . + [$perm] end')
    
    local safe_new_perms=$(escape_sql "${new_perms}")
    sqlite3 "${DB_FILE}" "UPDATE roles SET permissions = '${safe_new_perms}' WHERE name = '${safe_role}';"
    
    echo "{\"success\": true, \"permissions\": ${new_perms}}"
}

# Remover permissão de um cargo
permission_revoke() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    local permission="${3:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role=$(escape_role_name "${role_name}")
    local safe_permission=$(escape_sql "${permission}")
    
    # Verificar se actor é owner ou admin
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    # Não permitir modificar owner
    if [[ "${safe_role}" == "owner" ]]; then
        echo '{"success": false, "error": "cannot_modify_owner_role"}'
        return 1
    fi
    
    # Obter e modificar permissões
    local current_perms
    current_perms=$(sqlite3 "${DB_FILE}" "SELECT permissions FROM roles WHERE name = '${safe_role}' LIMIT 1;" 2>/dev/null)
    
    if ! validate_json "${current_perms}"; then
        echo '{"success": false, "error": "invalid_permissions_json"}'
        return 1
    fi
    
    local new_perms
    new_perms=$(echo "${current_perms}" | jq --arg perm "${safe_permission}" 'del(.[] | select(. == $perm))')
    
    local safe_new_perms=$(escape_sql "${new_perms}")
    sqlite3 "${DB_FILE}" "UPDATE roles SET permissions = '${safe_new_perms}' WHERE name = '${safe_role}';"
    
    echo "{\"success\": true, \"permissions\": ${new_perms}}"
}

# Listar todas as permissões disponíveis
permission_list_all() {
    cat <<'EOF'
{
  "owner_only": [
    {"name": "manage_admins", "description": "Criar/remover administradores"},
    {"name": "delete_users", "description": "Excluir usuários permanentemente"},
    {"name": "system_config", "description": "Modificar configurações do sistema"},
    {"name": "view_audit_logs", "description": "Ver logs de auditoria completos"}
  ],
  "admin_only": [
    {"name": "manage_roles", "description": "Criar/editar cargos"},
    {"name": "manage_users", "description": "Gerenciar usuários"},
    {"name": "pair_devices", "description": "Aprovar pareamento de dispositivos"},
    {"name": "view_users", "description": "Ver lista de usuários"}
  ],
  "general": [
    {"name": "chat", "description": "Conversar livremente com agentes"},
    {"name": "chat_limited", "description": "Conversação limitada (guest)"},
    {"name": "create_task", "description": "Criar novas tarefas"},
    {"name": "view_tasks", "description": "Ver tarefas"},
    {"name": "assign_tasks", "description": "Atribuir tarefas a outros"},
    {"name": "kick", "description": "Expulsar usuários de grupos"},
    {"name": "mute", "description": "Silenciar usuários"},
    {"name": "view_logs", "description": "Ver logs básicos"},
    {"name": "api_access", "description": "Acesso à API externa"}
  ]
}
EOF
}

# ============================================
# CLI
# ============================================

# Executar CLI apenas se o script foi chamado diretamente (não via source)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    case "${1:-}" in
        check)
            permission_check "${2}" "${3}"
            ;;
        check-any)
            shift
            permission_check_any "$@"
            ;;
        check-all)
            shift
            permission_check_all "$@"
            ;;
        hierarchy)
            hierarchy_check "${2}" "${3}" "${4:-modify}"
            ;;
        grant)
            permission_grant "${2}" "${3}" "${4}"
            ;;
        revoke)
            permission_revoke "${2}" "${3}" "${4}"
            ;;
        list)
            permission_list_all
            ;;
        *)
            echo "Uso: $0 {check|check-any|check-all|hierarchy|grant|revoke|list}"
            exit 1
            ;;
    esac
fi
