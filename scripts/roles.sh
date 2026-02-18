#!/bin/bash
# Auth System - Gerenciamento de Cargos
# Cria, edita, atribui e remove cargos
# VERSÃO SEGURA - Com proteção contra SQL Injection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
CONFIG_DIR="${SCRIPT_DIR}/config"
DB_FILE="${DATA_DIR}/users.db"

# Importar funções de segurança
source "${SCRIPT_DIR}/scripts/security.sh"

# Importar funções de permissão (se não estiverem definidas)
if ! type hierarchy_check >/dev/null 2>&1; then
    PERM_SCRIPT="${SCRIPT_DIR}/scripts/permissions.sh"
    if [[ -f "${PERM_SCRIPT}" ]]; then
        source "${PERM_SCRIPT}"
    fi
fi

# ============================================
# CRIAÇÃO E EDIÇÃO DE CARGOS
# ============================================

# Criar novo cargo
role_create() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    local level="${3:-10}"
    local permissions="${4:-[]}"
    local description="${5:-}"
    
    # Validar parâmetros
    if [[ -z "${role_name}" || -z "${actor_id}" ]]; then
        echo '{"success": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar todos os inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role_name=$(escape_role_name "${role_name}")
    local safe_level=$(escape_level "${level}")
    local safe_permissions=$(escape_sql "${permissions}")
    local safe_description=$(escape_sql "${description}")
    
    # Verificar se role_name é válido
    if [[ "${safe_role_name}" == "invalid" ]]; then
        echo '{"success": false, "error": "invalid_role_name"}'
        return 1
    fi
    
    # Verificar permissão do actor
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    # Validar nível (não pode criar cargo igual ou superior ao próprio)
    if [[ ${safe_level} -ge ${actor_level} ]]; then
        echo '{"success": false, "error": "cannot_create_role_with_equal_or_higher_level"}'
        return 1
    fi
    
    # Validar nome do cargo (protegidos)
    if [[ "${safe_role_name}" == "owner" || "${safe_role_name}" == "admin" ]]; then
        echo '{"success": false, "error": "reserved_role_name"}'
        return 1
    fi
    
    # Verificar se cargo já existe
    local existing
    existing=$(sqlite3 "${DB_FILE}" "SELECT name FROM roles WHERE name = '${safe_role_name}' LIMIT 1;" 2>/dev/null)
    
    if [[ -n "${existing}" ]]; then
        echo '{"success": false, "error": "role_already_exists"}'
        return 1
    fi
    
    # Criar cargo com transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        INSERT INTO roles (name, level, permissions, description, is_fixed, created_by) 
        VALUES ('${safe_role_name}', ${safe_level}, '${safe_permissions}', '${safe_description}', 0, '${safe_actor}');
        COMMIT;"
    
    # Sincronizar com JSONs
    sync_role_to_jsons "${safe_role_name}" "${safe_level}" "${safe_description}"
    
    echo "{\"success\": true, \"role\": {\"name\": \"${safe_role_name}\", \"level\": ${safe_level}}}"
}

# Sincronizar role com os arquivos JSON
sync_role_to_jsons() {
    local role_name="${1:-}"
    local level="${2:-10}"
    local description="${3:-}"
    
    [[ -z "${role_name}" ]] && return 1
    
    # Sanitizar
    local safe_role=$(escape_role_name "${role_name}")
    local safe_level=$(escape_level "${level}")
    local safe_description=$(escape_sql "${description}")
    
    # Adicionar behavior ao agent_behavior.json
    local behavior_file="${CONFIG_DIR}/agent_behavior.json"
    if [[ -f "${behavior_file}" ]]; then
        local tmp_file=$(mktemp)
        jq --arg role "${safe_role}" \
            '.behaviors[$role] = {
                "tone": "neutral",
                "prompt": "'"${safe_description:-Cargo customizado}"'",
                "style": {
                    "greeting": "Olá! Como posso ajudar?",
                    "formality": "média",
                    "verbosity": "normal",
                    "proactivity": "médio"
                }
            }' "${behavior_file}" > "${tmp_file}" && mv "${tmp_file}" "${behavior_file}"
    fi
    
    # Adicionar workspace rules
    local workspace_file="${CONFIG_DIR}/workspace_rules.json"
    if [[ -f "${workspace_file}" ]]; then
        local tmp_file=$(mktemp)
        jq --arg role "${safe_role}" \
            '.roles[$role] = {
                "read": [],
                "write": [],
                "exec": [],
                "forbidden": ["/config", "/data"]
            }' "${workspace_file}" > "${tmp_file}" && mv "${tmp_file}" "${workspace_file}"
    fi
}

# Editar cargo existente
role_update() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    local updates="${3:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role_name=$(escape_role_name "${role_name}")
    
    # Verificar permissão
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    # Não permitir modificar owner
    if [[ "${safe_role_name}" == "owner" ]]; then
        echo '{"success": false, "error": "cannot_modify_owner_role"}'
        return 1
    fi
    
    # Verificar se cargo existe
    local existing
    existing=$(sqlite3 "${DB_FILE}" "SELECT level FROM roles WHERE name = '${safe_role_name}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${existing}" ]]; then
        echo '{"success": false, "error": "role_not_found"}'
        return 1
    fi
    
    # Validar JSON de updates
    if ! validate_json "${updates}"; then
        echo '{"success": false, "error": "invalid_json"}'
        return 1
    fi
    
    # Processar updates
    local new_level=$(echo "${updates}" | jq -r '.level // empty')
    local new_permissions=$(echo "${updates}" | jq -r '.permissions // empty')
    local new_description=$(echo "${updates}" | jq -r '.description // empty')
    
    local sql_updates=()
    
    if [[ -n "${new_level}" ]]; then
        local safe_new_level=$(escape_level "${new_level}")
        # Validar que novo nível é menor que o do actor
        if [[ ${safe_new_level} -ge ${actor_level} ]]; then
            echo '{"success": false, "error": "cannot_set_level_equal_or_higher_than_own"}'
            return 1
        fi
        sql_updates+=("level = ${safe_new_level}")
    fi
    
    if [[ -n "${new_permissions}" ]]; then
        local safe_perms=$(escape_sql "${new_permissions}")
        sql_updates+=("permissions = '${safe_perms}'")
    fi
    
    if [[ -n "${new_description}" ]]; then
        local safe_desc=$(escape_sql "${new_description}")
        sql_updates+=("description = '${safe_desc}'")
    fi
    
    if [[ ${#sql_updates[@]} -eq 0 ]]; then
        echo '{"success": true, "message": "no_changes"}'
        return 0
    fi
    
    local sql=$(IFS=', '; echo "${sql_updates[*]}")
    sqlite3 "${DB_FILE}" "UPDATE roles SET ${sql} WHERE name = '${safe_role_name}';"
    
    echo '{"success": true}'
}

# Deletar cargo
role_delete() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role_name=$(escape_role_name "${role_name}")
    
    # Verificar permissão
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 100 ]]; then
        echo '{"success": false, "error": "only_owner_can_delete_roles"}'
        return 1
    fi
    
    # Não permitir deletar cargos do sistema
    if [[ "${safe_role_name}" == "owner" || "${safe_role_name}" == "admin" || "${safe_role_name}" == "guest" ]]; then
        echo '{"success": false, "error": "cannot_delete_system_role"}'
        return 1
    fi
    
    # Usar transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        UPDATE users SET role = 'guest', level = 0 WHERE role = '${safe_role_name}';
        DELETE FROM roles WHERE name = '${safe_role_name}';
        COMMIT;"
    
    # Remover dos JSONs
    remove_role_from_jsons "${safe_role_name}"
    
    echo '{"success": true}'
}

# Remover role dos arquivos JSON
remove_role_from_jsons() {
    local role_name="${1:-}"
    
    [[ -z "${role_name}" ]] && return 1
    
    local safe_role=$(escape_role_name "${role_name}")
    
    # Remover do agent_behavior.json
    local behavior_file="${CONFIG_DIR}/agent_behavior.json"
    if [[ -f "${behavior_file}" ]]; then
        local tmp_file=$(mktemp)
        jq --arg role "${safe_role}" 'del(.behaviors[$role])' "${behavior_file}" > "${tmp_file}" 2>/dev/null && mv "${tmp_file}" "${behavior_file}"
    fi
    
    # Remover do workspace_rules.json
    local workspace_file="${CONFIG_DIR}/workspace_rules.json"
    if [[ -f "${workspace_file}" ]]; then
        local tmp_file=$(mktemp)
        jq --arg role "${safe_role}" 'del(.roles[$role])' "${workspace_file}" > "${tmp_file}" 2>/dev/null && mv "${tmp_file}" "${workspace_file}"
    fi
}

# ============================================
# ATRIBUIÇÃO DE CARGOS
# ============================================

# Atribuir cargo a usuário
role_assign() {
    local actor_id="${1:-}"
    local target_id="${2:-}"
    local role_name="${3:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_target=$(escape_id "${target_id}")
    local safe_role=$(escape_role_name "${role_name}")
    
    # Verificar hierarquia
    local hierarchy_result
    hierarchy_result=$(hierarchy_check "${safe_actor}" "${safe_target}" "assign_role")
    
    if ! echo "${hierarchy_result}" | jq -e '.allowed' >/dev/null 2>&1; then
        echo "${hierarchy_result}"
        return 1
    fi
    
    # Verificar se cargo existe e obter nível
    local role_data
    role_data=$(sqlite3 "${DB_FILE}" "SELECT level FROM roles WHERE name = '${safe_role}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${role_data}" ]]; then
        echo '{"success": false, "error": "role_not_found"}'
        return 1
    fi
    
    local role_level=${role_data}
    
    # Obter nível do actor
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    # Não pode atribuir cargo igual ou superior ao próprio
    if [[ ${role_level} -ge ${actor_level} ]]; then
        echo '{"success": false, "error": "cannot_assign_role_equal_or_higher_than_own"}'
        return 1
    fi
    
    # Atribuir cargo
    sqlite3 "${DB_FILE}" "UPDATE users SET role = '${safe_role}', level = ${role_level} WHERE id = '${safe_target}';"
    
    # Log de auditoria com dados mascarados
    local masked_actor=$(mask_sensitive "${actor_id}" "id")
    local masked_target=$(mask_sensitive "${target_id}" "id")
    echo "$(date -Iseconds) | ROLE_ASSIGNED | ${masked_actor} | ${masked_target} | ${safe_role}" >> "${DATA_DIR}/audit.log"
    
    echo "{\"success\": true, \"new_role\": \"${safe_role}\", \"new_level\": ${role_level}}"
}

# Remover cargo de usuário (rebaixar para guest)
role_revoke() {
    local actor_id="${1:-}"
    local target_id="${2:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_target=$(escape_id "${target_id}")
    
    # Verificar hierarquia
    local hierarchy_result
    hierarchy_result=$(hierarchy_check "${safe_actor}" "${safe_target}" "revoke_role")
    
    if ! echo "${hierarchy_result}" | jq -e '.allowed' >/dev/null 2>&1; then
        echo "${hierarchy_result}"
        return 1
    fi
    
    # Rebaixar para guest
    sqlite3 "${DB_FILE}" "UPDATE users SET role = 'guest', level = 0 WHERE id = '${safe_target}';"
    
    # Log com dados mascarados
    local masked_actor=$(mask_sensitive "${actor_id}" "id")
    local masked_target=$(mask_sensitive "${target_id}" "id")
    echo "$(date -Iseconds) | ROLE_REVOKED | ${masked_actor} | ${masked_target}" >> "${DATA_DIR}/audit.log"
    
    echo '{"success": true, "new_role": "guest"}'
}

# Promover usuário para admin
role_promote_to_admin() {
    local actor_id="${1:-}"
    local target_id="${2:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_target=$(escape_id "${target_id}")
    
    # Apenas owner pode promover para admin
    local actor_role
    actor_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null)
    
    if [[ "${actor_role}" != "owner" ]]; then
        echo '{"success": false, "error": "only_owner_can_promote_to_admin"}'
        return 1
    fi
    
    # Verificar hierarquia
    local hierarchy_result
    hierarchy_result=$(hierarchy_check "${safe_actor}" "${safe_target}" "promote")
    
    if ! echo "${hierarchy_result}" | jq -e '.allowed' >/dev/null 2>&1; then
        echo "${hierarchy_result}"
        return 1
    fi
    
    # Promover
    sqlite3 "${DB_FILE}" "UPDATE users SET role = 'admin', level = 50 WHERE id = '${safe_target}';"
    
    # Log mascarado
    local masked_actor=$(mask_sensitive "${actor_id}" "id")
    local masked_target=$(mask_sensitive "${target_id}" "id")
    echo "$(date -Iseconds) | PROMOTED_TO_ADMIN | ${masked_actor} | ${masked_target}" >> "${DATA_DIR}/audit.log"
    
    echo '{"success": true}'
}

# ============================================
# LISTAGEM
# ============================================

# Listar todos os cargos
role_list() {
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object(
        'name', name,
        'level', level,
        'permissions', permissions,
        'description', description
    )) FROM roles ORDER BY level DESC;" 2>/dev/null || echo '[]'
}

# Obter detalhes de um cargo
role_get() {
    local role_name="${1:-}"
    local safe_role=$(escape_role_name "${role_name}")
    
    sqlite3 "${DB_FILE}" "SELECT json_object(
        'name', name,
        'level', level,
        'permissions', permissions,
        'description', description,
        'created_at', created_at
    ) FROM roles WHERE name = '${safe_role}' LIMIT 1;" 2>/dev/null || echo 'null'
}

# Listar usuários por cargo
role_list_users() {
    local role_name="${1:-}"
    local safe_role=$(escape_role_name "${role_name}")
    
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object(
        'id', id,
        'name', name,
        'status', status,
        'created_at', created_at
    )) FROM users WHERE role = '${safe_role}';" 2>/dev/null || echo '[]'
}

# ============================================
# GERENCIAMENTO DE TOOLS POR ROLE
# ============================================

# Adicionar tool permitida a uma role
role_add_tool() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    local tool_name="${3:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role=$(escape_role_name "${role_name}")
    local safe_tool=$(escape_sql "${tool_name}")
    
    # Verificar permissão (só owner pode)
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 100 ]]; then
        echo '{"success": false, "error": "only_owner_can_modify_tool_permissions"}'
        return 1
    fi
    
    # Verificar se role existe
    local exists
    exists=$(sqlite3 "${DB_FILE}" "SELECT name FROM roles WHERE name = '${safe_role}' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${exists}" ]]; then
        echo '{"success": false, "error": "role_not_found"}'
        return 1
    fi
    
    # Atualizar tool_permissions.json
    local tool_file="${CONFIG_DIR}/tool_permissions.json"
    if [[ ! -f "${tool_file}" ]]; then
        echo '{"success": false, "error": "tool_permissions_config_not_found"}'
        return 1
    fi
    
    # Verificar se tool existe
    local tool_exists
    tool_exists=$(jq -r --arg tool "${safe_tool}" '.tools | has($tool)' "${tool_file}")
    
    if [[ "${tool_exists}" != "true" ]]; then
        echo '{"success": false, "error": "tool_not_found"}'
        return 1
    fi
    
    # Adicionar role ao allowed_for da tool
    local tmp_file=$(mktemp)
    jq --arg tool "${safe_tool}" --arg role "${safe_role}" '
        .tools[$tool].allowed_for = (.tools[$tool].allowed_for + [$role] | unique)
    ' "${tool_file}" > "${tmp_file}" && mv "${tmp_file}" "${tool_file}"
    
    echo "{\"success\": true, \"role\": \"${safe_role}\", \"tool\": \"${safe_tool}\"}"
}

# Remover tool de uma role
role_remove_tool() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    local tool_name="${3:-}"
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role=$(escape_role_name "${role_name}")
    local safe_tool=$(escape_sql "${tool_name}")
    
    # Verificar permissão (só owner pode)
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 100 ]]; then
        echo '{"success": false, "error": "only_owner_can_modify_tool_permissions"}'
        return 1
    fi
    
    # Remover role do allowed_for da tool
    local tool_file="${CONFIG_DIR}/tool_permissions.json"
    local tmp_file=$(mktemp)
    
    jq --arg tool "${safe_tool}" --arg role "${safe_role}" '
        .tools[$tool].allowed_for = (.tools[$tool].allowed_for | map(select(. != $role)))
    ' "${tool_file}" > "${tmp_file}" && mv "${tmp_file}" "${tool_file}"
    
    echo "{\"success\": true, \"role\": \"${safe_role}\", \"tool\": \"${safe_tool}\"}"
}

# Listar tools permitidas para uma role
role_list_tools() {
    local role_name="${1:-}"
    local safe_role=$(escape_role_name "${role_name}")
    
    local tool_file="${CONFIG_DIR}/tool_permissions.json"
    
    jq -r --arg role "${safe_role}" '
        [.tools | to_entries[] | select(.value.allowed_for | index($role))] | 
        from_entries | 
        keys
    ' "${tool_file}" 2>/dev/null || echo '[]'
}

# Atualizar workspace paths de uma role
role_set_workspace() {
    local actor_id="${1:-}"
    local role_name="${2:-}"
    local access_type="${3:-read}"  # read, write, exec, forbidden
    local paths="${4:-}"  # JSON array
    
    # Sanitizar inputs
    local safe_actor=$(escape_id "${actor_id}")
    local safe_role=$(escape_role_name "${role_name}")
    local safe_access=$(escape_sql "${access_type}")
    
    # Verificar permissão
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${safe_actor}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 50 ]]; then
        echo '{"success": false, "error": "unauthorized"}'
        return 1
    fi
    
    # Validar JSON de paths
    if ! validate_json "${paths}"; then
        echo '{"success": false, "error": "invalid_paths_json"}'
        return 1
    fi
    
    # Atualizar workspace_rules.json
    local workspace_file="${CONFIG_DIR}/workspace_rules.json"
    local tmp_file=$(mktemp)
    
    jq --arg role "${safe_role}" --arg access "${safe_access}" --argjson paths "${paths}" '
        .roles[$role][$access] = $paths
    ' "${workspace_file}" > "${tmp_file}" && mv "${tmp_file}" "${workspace_file}"
    
    echo "{\"success\": true, \"role\": \"${safe_role}\", \"access\": \"${safe_access}\"}"
}

# ============================================
# CLI
# ============================================

case "${1:-}" in
    create)
        role_create "${2}" "${3}" "${4:-10}" "${5:-[]}" "${6:-}"
        ;;
    update)
        role_update "${2}" "${3}" "${4:-}"
        ;;
    delete)
        role_delete "${2}" "${3}"
        ;;
    assign)
        role_assign "${2}" "${3}" "${4}"
        ;;
    revoke)
        role_revoke "${2}" "${3}"
        ;;
    promote-admin)
        role_promote_to_admin "${2}" "${3}"
        ;;
    list)
        role_list
        ;;
    get)
        role_get "${2}"
        ;;
    list-users)
        role_list_users "${2}"
        ;;
    add-tool)
        role_add_tool "${2}" "${3}" "${4}"
        ;;
    remove-tool)
        role_remove_tool "${2}" "${3}" "${4}"
        ;;
    list-tools)
        role_list_tools "${2}"
        ;;
    set-workspace)
        role_set_workspace "${2}" "${3}" "${4}" "${5:-[]}"
        ;;
    *)
        echo "Uso: $0 <comando> [argumentos]"
        echo ""
        echo "Comandos de Cargos:"
        echo "  create <actor> <name> [level] [permissions] [desc]  - Criar cargo"
        echo "  update <actor> <name> <json>                        - Atualizar cargo"
        echo "  delete <actor> <name>                               - Deletar cargo"
        echo "  list                                                - Listar cargos"
        echo "  get <name>                                          - Detalhes do cargo"
        echo ""
        echo "Comandos de Atribuição:"
        echo "  assign <actor> <user> <role>                        - Atribuir cargo"
        echo "  revoke <actor> <user>                               - Revogar cargo"
        echo "  promote-admin <actor> <user>                        - Promover a admin"
        echo "  list-users <role>                                   - Listar usuários do cargo"
        echo ""
        echo "Comandos de Tools:"
        echo "  add-tool <actor> <role> <tool>                      - Permitir tool"
        echo "  remove-tool <actor> <role> <tool>                   - Remover tool"
        echo "  list-tools <role>                                   - Listar tools permitidas"
        echo ""
        echo "Comandos de Workspace:"
        echo "  set-workspace <actor> <role> <type> <paths_json>    - Configurar paths"
        echo "    <type>: read | write | exec | forbidden"
        exit 1
        ;;
esac
