#!/bin/bash
# Auth System - Gatekeeper
# Verifica permissões antes de permitir uso de tools/features do OpenClaw
# VERSÃO SEGURA - Com proteção contra SQL Injection e Path Traversal

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
CONFIG_DIR="${SCRIPT_DIR}/config"
DB_FILE="${DATA_DIR}/users.db"

# Importar funções de segurança
source "${SCRIPT_DIR}/scripts/security.sh"

# ============================================
# VERIFICAÇÃO DE TOOLS
# ============================================

# Verificar se usuário pode usar uma tool específica
gatekeeper_check_tool() {
    local user_id="${1:-}"
    local tool_name="${2:-}"
    local context="${3:-}"  # Opcional: path, url, etc.
    
    if [[ -z "${user_id}" || -z "${tool_name}" ]]; then
        echo '{"allowed": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_user_id=$(escape_id "${user_id}")
    local safe_tool=$(escape_sql "${tool_name}")
    
    # Obter cargo do usuário
    local user_role
    user_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null)
    
    if [[ -z "${user_role}" ]]; then
        user_role="guest"
    fi
    
    # Owner tem acesso a tudo
    if [[ "${user_role}" == "owner" ]]; then
        echo "{\"allowed\": true, \"role\": \"owner\", \"tool\": \"${safe_tool}\"}"
        return 0
    fi
    
    # Carregar configurações de tools
    local tool_config
    tool_config=$(jq -r ".tools.\"${safe_tool}\"" "${CONFIG_DIR}/tool_permissions.json" 2>/dev/null)
    
    if [[ -z "${tool_config}" || "${tool_config}" == "null" ]]; then
        # Tool não encontrada - negar por padrão
        echo "{\"allowed\": false, \"error\": \"tool_not_configured\", \"tool\": \"${safe_tool}\"}"
        return 1
    fi
    
    # Verificar se cargo está na lista de permitidos
    local allowed_roles
    allowed_roles=$(echo "${tool_config}" | jq -r '.allowed_for // []')
    
    if echo "${allowed_roles}" | jq -e "index(\"${user_role}\")" >/dev/null 2>&1; then
        # Verificar restrições adicionais por cargo
        local restrictions
        restrictions=$(echo "${tool_config}" | jq -r ".path_restrictions.\"${user_role}\" // .channel_restrictions.\"${user_role}\" // .options.\"${user_role}\" // null")
        
        if [[ "${restrictions}" != "null" && -n "${context}" ]]; then
            # Validar contexto (path)
            local safe_context=$(sanitize_path "${context}")
            
            # Verificar se contexto é permitido
            local is_allowed=false
            
            # Para path restrictions
            if echo "${tool_config}" | jq -e '.path_restrictions' >/dev/null 2>&1; then
                local allowed_paths
                allowed_paths=$(echo "${restrictions}" | jq -r '.[]')
                
                while IFS= read -r path; do
                    if [[ "${safe_context}" == "${path}"* ]]; then
                        is_allowed=true
                        break
                    fi
                done <<< "${allowed_paths}"
                
                if [[ "${is_allowed}" != "true" ]]; then
                    echo "{\"allowed\": false, \"error\": \"path_restricted\", \"tool\": \"${safe_tool}\", \"context\": \"${safe_context}\"}"
                    return 1
                fi
            fi
        fi
        
        echo "{\"allowed\": true, \"role\": \"${user_role}\", \"tool\": \"${safe_tool}\"}"
        return 0
    fi
    
    echo "{\"allowed\": false, \"error\": \"permission_denied\", \"tool\": \"${safe_tool}\", \"role\": \"${user_role}\", \"required_roles\": ${allowed_roles}}"
    return 1
}

# Verificar se usuário pode usar uma feature
gatekeeper_check_feature() {
    local user_id="${1:-}"
    local feature_name="${2:-}"
    
    if [[ -z "${user_id}" || -z "${feature_name}" ]]; then
        echo '{"allowed": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_user_id=$(escape_id "${user_id}")
    local safe_feature=$(escape_sql "${feature_name}")
    
    local user_role
    user_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    
    if [[ "${user_role}" == "owner" ]]; then
        echo "{\"allowed\": true, \"feature\": \"${safe_feature}\"}"
        return 0
    fi
    
    local feature_config
    feature_config=$(jq -r ".features.\"${safe_feature}\"" "${CONFIG_DIR}/tool_permissions.json" 2>/dev/null)
    
    if [[ -z "${feature_config}" || "${feature_config}" == "null" ]]; then
        echo "{\"allowed\": false, \"error\": \"feature_not_configured\"}"
        return 1
    fi
    
    local allowed_roles
    allowed_roles=$(echo "${feature_config}" | jq -r '.allowed_for // []')
    
    if echo "${allowed_roles}" | jq -e "index(\"${user_role}\")" >/dev/null 2>&1; then
        echo "{\"allowed\": true, \"feature\": \"${safe_feature}\"}"
        return 0
    fi
    
    echo "{\"allowed\": false, \"error\": \"feature_not_allowed\", \"feature\": \"${safe_feature}\", \"role\": \"${user_role}\"}"
    return 1
}

# ============================================
# BEHAVIOR PROMPTS
# ============================================

# Obter prompt de comportamento para um cargo
gatekeeper_get_behavior() {
    local user_id="${1:-}"
    
    # Sanitizar input
    local safe_user_id=$(escape_id "${user_id}")
    
    local user_role
    user_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    
    local safe_role=$(escape_sql "${user_role}")
    
    local behavior
    behavior=$(jq -r ".behaviors.\"${safe_role}\" // .default_behavior" "${CONFIG_DIR}/agent_behavior.json" 2>/dev/null)
    
    if [[ -z "${behavior}" || "${behavior}" == "null" ]]; then
        behavior=$(jq -r '.default_behavior' "${CONFIG_DIR}/agent_behavior.json")
    fi
    
    echo "${behavior}"
}

# Obter estilo de conversa para um cargo
gatekeeper_get_style() {
    local user_id="${1:-}"
    local safe_user_id=$(escape_id "${user_id}")
    
    local user_role
    user_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    local safe_role=$(escape_sql "${user_role}")
    
    jq -r ".behaviors.\"${safe_role}\".style // .default_behavior.style" "${CONFIG_DIR}/agent_behavior.json" 2>/dev/null
}

# Obter tom de conversa
gatekeeper_get_tone() {
    local user_id="${1:-}"
    local safe_user_id=$(escape_id "${user_id}")
    
    local user_role
    user_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    local safe_role=$(escape_sql "${user_role}")
    
    jq -r ".behaviors.\"${safe_role}\".tone // .default_behavior.tone" "${CONFIG_DIR}/agent_behavior.json" 2>/dev/null
}

# ============================================
# VALIDAÇÃO DE AÇÕES PERIGOSAS
# ============================================

# Verificar se ação requer confirmação
gatekeeper_requires_confirmation() {
    local action="${1:-}"
    local user_role="${2:-guest}"
    
    local safe_action=$(escape_sql "${action}")
    
    local dangerous
    dangerous=$(jq -r '.dangerous_actions.require_confirmation[]' "${CONFIG_DIR}/tool_permissions.json" 2>/dev/null)
    
    if echo "${dangerous}" | grep -q "^${safe_action}$"; then
        if [[ "${user_role}" != "owner" ]]; then
            echo "{\"requires_confirmation\": true, \"action\": \"${safe_action}\"}"
            return 0
        fi
    fi
    
    echo '{"requires_confirmation": false}'
}

# Verificar se ação está bloqueada para não-owners
gatekeeper_is_blocked() {
    local action="${1:-}"
    local user_role="${2:-guest}"
    
    local safe_action=$(escape_sql "${action}")
    
    local blocked
    blocked=$(jq -r '.dangerous_actions.blocked_for_non_owner[]' "${CONFIG_DIR}/tool_permissions.json" 2>/dev/null)
    
    if echo "${blocked}" | grep -q "^${safe_action}$" && [[ "${user_role}" != "owner" ]]; then
        echo '{"blocked": true, "reason": "owner_only_action"}'
        return 0
    fi
    
    echo '{"blocked": false}'
}

# ============================================
# GERAÇÃO DE MENSAGENS
# ============================================

# Gerar mensagem de acesso negado personalizada
gatekeeper_deny_message() {
    local tool_name="${1:-}"
    local user_role="${2:-guest}"
    
    case "${user_role}" in
        guest)
            echo "Desculpe, visitantes não têm acesso a esta funcionalidade. Registre-se para desbloquear mais recursos."
            ;;
        member)
            echo "Desculpe, esta funcionalidade está disponível apenas para administradores ou superiores."
            ;;
        moderator)
            echo "Desculpe, esta funcionalidade requer privilégios de administrador."
            ;;
        admin)
            echo "Desculpe, esta funcionalidade está restrita ao Owner do sistema."
            ;;
        *)
            echo "Acesso negado. Você não tem permissão para usar esta funcionalidade."
            ;;
    esac
}

# ============================================
# LISTAGEM
# ============================================

# Listar tools disponíveis para um cargo
gatekeeper_list_available_tools() {
    local user_role="${1:-guest}"
    local safe_role=$(escape_sql "${user_role}")
    
    if [[ "${safe_role}" == "owner" ]]; then
        jq -r '.tools | keys' "${CONFIG_DIR}/tool_permissions.json"
        return 0
    fi
    
    jq -r --arg role "${safe_role}" '
        [.tools | to_entries[] | select(.value.allowed_for | index($role))] | from_entries | keys
    ' "${CONFIG_DIR}/tool_permissions.json"
}

# Listar features disponíveis para um cargo
gatekeeper_list_available_features() {
    local user_role="${1:-guest}"
    local safe_role=$(escape_sql "${user_role}")
    
    if [[ "${safe_role}" == "owner" ]]; then
        jq -r '.features | keys' "${CONFIG_DIR}/tool_permissions.json"
        return 0
    fi
    
    jq -r --arg role "${safe_role}" '
        [.features | to_entries[] | select(.value.allowed_for | index($role))] | from_entries | keys
    ' "${CONFIG_DIR}/tool_permissions.json"
}

# ============================================
# WORKSPACE ACCESS (com proteção Path Traversal)
# ============================================

# Resolver path com @self substituído pelo ID do agent
gatekeeper_resolve_path() {
    local path="${1:-}"
    local agent_id="${2:-}"
    
    # Validar e sanitizar path
    local safe_path=$(sanitize_path "${path}")
    local safe_agent=$(escape_id "${agent_id}")
    
    # Substituir @self pelo ID do agent
    echo "${safe_path//@self/${safe_agent}}"
}

# Verificar se usuário pode acessar um path (read/write/exec)
gatekeeper_check_path() {
    local user_id="${1:-}"
    local path="${2:-}"
    local access_type="${3:-read}"  # read, write, exec
    
    if [[ -z "${user_id}" || -z "${path}" ]]; then
        echo '{"allowed": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_user_id=$(escape_id "${user_id}")
    local safe_access_type=$(escape_sql "${access_type}")
    
    # Validar path contra traversal
    if ! validate_path "${path}"; then
        echo "{\"allowed\": false, \"error\": \"invalid_path\", \"path\": \"$(mask_sensitive "${path}")\"}"
        return 1
    fi
    
    # Obter cargo do usuário
    local user_role
    user_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    
    # Owner tem acesso total
    if [[ "${user_role}" == "owner" ]]; then
        echo "{\"allowed\": true, \"role\": \"owner\", \"path\": \"$(sanitize_path "${path}")\", \"access\": \"${safe_access_type}\"}"
        return 0
    fi
    
    # Carregar regras de workspace
    local workspace_config="${CONFIG_DIR}/workspace_rules.json"
    
    if [[ ! -f "${workspace_config}" ]]; then
        echo '{"allowed": false, "error": "workspace_rules_not_configured"}'
        return 1
    fi
    
    # Resolver path com @self
    local resolved_path
    resolved_path=$(gatekeeper_resolve_path "${path}" "${safe_user_id}")
    
    # Obter regras do cargo
    local safe_role=$(escape_sql "${user_role}")
    local role_config
    role_config=$(jq -r ".roles.\"${safe_role}\"" "${workspace_config}" 2>/dev/null)
    
    if [[ -z "${role_config}" || "${role_config}" == "null" ]]; then
        echo "{\"allowed\": false, \"error\": \"role_not_configured\", \"role\": \"${safe_role}\"}"
        return 1
    fi
    
    # Obter lista de paths permitidos para o tipo de acesso
    local allowed_paths
    allowed_paths=$(echo "${role_config}" | jq -r ".${safe_access_type} // []")
    
    # Verificar paths proibidos primeiro
    local forbidden_paths
    forbidden_paths=$(echo "${role_config}" | jq -r '.forbidden // []')
    
    if [[ "${forbidden_paths}" != "null" && "${forbidden_paths}" != "[]" ]]; then
        while IFS= read -r forbidden; do
            local safe_forbidden=$(sanitize_path "${forbidden}")
            if [[ "${resolved_path}" == "${safe_forbidden}"* ]]; then
                echo "{\"allowed\": false, \"error\": \"path_forbidden\", \"path\": \"$(mask_sensitive "${resolved_path}")\"}"
                return 1
            fi
        done <<< "$(echo "${forbidden_paths}" | jq -r '.[]')"
    fi
    
    # Verificar se há curinga (*)
    if echo "${allowed_paths}" | jq -e 'index("*")' >/dev/null 2>&1; then
        echo "{\"allowed\": true, \"role\": \"${safe_role}\", \"path\": \"$(sanitize_path "${resolved_path}")\", \"access\": \"${safe_access_type}\"}"
        return 0
    fi
    
    # Verificar se path está na lista de permitidos
    while IFS= read -r allowed; do
        local resolved_allowed
        resolved_allowed=$(gatekeeper_resolve_path "${allowed}" "${safe_user_id}")
        
        if [[ "${resolved_path}" == "${resolved_allowed}"* ]]; then
            echo "{\"allowed\": true, \"role\": \"${safe_role}\", \"path\": \"$(sanitize_path "${resolved_path}")\", \"access\": \"${safe_access_type}\"}"
            return 0
        fi
    done <<< "$(echo "${allowed_paths}" | jq -r '.[]')"
    
    # Verificar compartilhamento entre agents
    local sharing_check
    sharing_check=$(gatekeeper_check_sharing "${safe_user_id}" "${resolved_path}" "${safe_access_type}")
    
    if echo "${sharing_check}" | jq -e '.allowed' >/dev/null 2>&1; then
        echo "${sharing_check}"
        return 0
    fi
    
    echo "{\"allowed\": false, \"error\": \"path_not_allowed\", \"path\": \"$(mask_sensitive "${resolved_path}")\", \"access\": \"${safe_access_type}\", \"role\": \"${safe_role}\"}"
    return 1
}

# Verificar compartilhamento entre agents
gatekeeper_check_sharing() {
    local user_id="${1:-}"
    local path="${2:-}"
    local access_type="${3:-read}"
    
    local workspace_config="${CONFIG_DIR}/workspace_rules.json"
    
    # Buscar regras de compartilhamento
    local sharing_rules
    sharing_rules=$(jq -r '.sharing.rules' "${workspace_config}" 2>/dev/null)
    
    if [[ -z "${sharing_rules}" || "${sharing_rules}" == "null" ]]; then
        echo '{"allowed": false}'
        return 1
    fi
    
    # Verificar cada regra de compartilhamento
    local num_rules
    num_rules=$(echo "${sharing_rules}" | jq 'length')
    
    for ((i=0; i<num_rules; i++)); do
        local rule
        rule=$(echo "${sharing_rules}" | jq ".[$i]")
        
        # Verificar se usuário está na lista de agents da regra
        local agents
        agents=$(echo "${rule}" | jq -r '.agents // []')
        
        local in_list=false
        while IFS= read -r agent; do
            if [[ "${agent}" == "${user_id}" ]]; then
                in_list=true
                break
            fi
        done <<< "$(echo "${agents}" | jq -r '.[]')"
        
        # Verificar regras de can_read se existir
        if [[ "${in_list}" != "true" ]]; then
            local can_read_list
            can_read_list=$(echo "${rule}" | jq -r '.can_read // []')
            
            while IFS= read -r agent; do
                if [[ "${agent}" == "${user_id}" ]]; then
                    in_list=true
                    break
                fi
            done <<< "$(echo "${can_read_list}" | jq -r '.[]')"
        fi
        
        if [[ "${in_list}" == "true" ]]; then
            # Verificar se path está nos paths compartilhados
            local shared_paths
            shared_paths=$(echo "${rule}" | jq -r '.paths // []')
            
            while IFS= read -r shared_path; do
                local safe_shared=$(sanitize_path "${shared_path}")
                if [[ "${path}" == "${safe_shared}"* ]]; then
                    local rule_access
                    rule_access=$(echo "${rule}" | jq -r '.access')
                    
                    # Verificar se tipo de acesso é permitido
                    if [[ "${rule_access}" == "read-write" ]] || \
                       [[ "${rule_access}" == "read-only" && "${access_type}" == "read" ]]; then
                        local purpose
                        purpose=$(echo "${rule}" | jq -r '.purpose // "shared access"')
                        echo "{\"allowed\": true, \"shared\": true, \"purpose\": \"${purpose}\", \"path\": \"$(mask_sensitive "${path}")\"}"
                        return 0
                    fi
                fi
            done <<< "$(echo "${shared_paths}" | jq -r '.[]')"
        fi
    done
    
    echo '{"allowed": false}'
    return 1
}

# Criar workspace para novo agent
gatekeeper_create_agent_workspace() {
    local agent_id="${1:-}"
    local agent_role="${2:-agent-specialist}"
    
    if [[ -z "${agent_id}" ]]; then
        echo '{"success": false, "error": "missing_agent_id"}'
        return 1
    fi
    
    # Sanitizar inputs
    local safe_agent_id=$(escape_id "${agent_id}")
    local safe_agent_role=$(escape_role_name "${agent_role}")
    
    local workspace_config="${CONFIG_DIR}/workspace_rules.json"
    local workspace_root=$(jq -r '.workspace_root // "/workspace"' "${workspace_config}")
    local agent_dir="${workspace_root}/agents/${safe_agent_id}"
    
    # Validar que agent_dir está dentro do workspace
    if ! validate_path "${agent_dir}"; then
        echo '{"success": false, "error": "invalid_agent_id"}'
        return 1
    fi
    
    # Criar diretórios
    local dirs
    dirs=$(jq -r '.templates.new_agent.directories[]' "${workspace_config}" 2>/dev/null)
    
    for dir in $dirs; do
        local safe_dir=$(sanitize_path "${dir}")
        mkdir -p "${agent_dir}/${safe_dir}"
    done
    
    # Criar arquivos padrão
    local files
    files=$(jq -r '.templates.new_agent.files[]' "${workspace_config}" 2>/dev/null)
    
    for file in $files; do
        local file_path="${agent_dir}/${file}"
        if [[ ! -f "${file_path}" ]]; then
            case "${file}" in
                "SOUL.md")
                    cat > "${file_path}" << EOF
# SOUL.md — ${safe_agent_id}

## Personalidade
[Defina a personalidade do agent]

## Especialidades
- [Liste as especialidades]

## Workspace
- Leitura: /workspace/team, /workspace/agents/${safe_agent_id}
- Escrita: /workspace/team, /workspace/agents/${safe_agent_id}
EOF
                    ;;
                "memory/WORKING.md")
                    cat > "${file_path}" << EOF
# WORKING.md — ${safe_agent_id}

## Status
IDLE

## Tarefa Atual
Nenhuma

## Próximos Passos
- Aguardando instruções
EOF
                    ;;
            esac
        fi
    done
    
    echo "{\"success\": true, \"workspace\": \"${agent_dir}\"}"
}

# Listar workspaces acessíveis por um usuário
gatekeeper_list_accessible_workspaces() {
    local user_id="${1:-}"
    local safe_user_id=$(escape_id "${user_id}")
    
    local user_role
    user_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_user_id}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    
    local workspace_config="${CONFIG_DIR}/workspace_rules.json"
    
    if [[ "${user_role}" == "owner" ]]; then
        # Owner vê tudo
        local workspace_root=$(jq -r '.workspace_root' "${workspace_config}")
        find "${workspace_root}" -type d -maxdepth 2 2>/dev/null | jq -R -s 'split("\n") | map(select(length > 0))'
        return 0
    fi
    
    local safe_role=$(escape_sql "${user_role}")
    local role_config
    role_config=$(jq -r ".roles.\"${safe_role}\"" "${workspace_config}" 2>/dev/null)
    
    # Coletar todos os paths permitidos
    local read_paths=$(echo "${role_config}" | jq -r '.read // []')
    local write_paths=$(echo "${role_config}" | jq -r '.write // []')
    
    echo "${read_paths}" "${write_paths}" | jq -s 'add | unique'
}

# ============================================
# AGENT MANAGEMENT
# ============================================

# Criar novo agent com behavior personalizado
gatekeeper_create_agent() {
    local requester_id="${1:-}"
    local agent_id="${2:-}"
    local agent_name="${3:-}"
    local agent_role="${4:-agent-specialist}"
    local behavior_json="${5:-}"
    
    # Sanitizar todos os inputs
    local safe_requester=$(escape_id "${requester_id}")
    local safe_agent_id=$(escape_id "${agent_id}")
    local safe_agent_name=$(escape_sql "${agent_name}")
    local safe_agent_role=$(escape_role_name "${agent_role}")
    
    # Verificar permissão do requester
    local requester_role
    requester_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_requester}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    
    if [[ "${requester_role}" != "owner" && "${requester_role}" != "admin" ]]; then
        echo '{"success": false, "error": "permission_denied", "message": "Apenas Owner ou Admin podem criar agents"}'
        return 1
    fi
    
    if [[ -z "${safe_agent_id}" || -z "${safe_agent_name}" ]]; then
        echo '{"success": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Verificar se agent já existe
    local existing
    existing=$(sqlite3 "${DB_FILE}" "SELECT id FROM users WHERE id = '${safe_agent_id}' LIMIT 1;" 2>/dev/null)
    
    if [[ -n "${existing}" ]]; then
        echo '{"success": false, "error": "agent_already_exists"}'
        return 1
    fi
    
    # Validar behavior_json se fornecido
    if [[ -n "${behavior_json}" ]]; then
        if ! validate_json "${behavior_json}"; then
            echo '{"success": false, "error": "invalid_behavior_json"}'
            return 1
        fi
    fi
    
    # Inserir agent no banco com transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        INSERT INTO users (id, name, role, status, is_agent, created_at) 
        VALUES ('${safe_agent_id}', '${safe_agent_name}', '${safe_agent_role}', 'active', 1, datetime('now'));
        COMMIT;"
    
    # Criar behavior personalizado
    if [[ -n "${behavior_json}" ]]; then
        # Adicionar behavior ao agent_behavior.json
        local behavior_file="${CONFIG_DIR}/agent_behavior.json"
        
        # Usar tempfile para operação atômica
        local tmp_file=$(mktemp)
        
        jq --arg id "${safe_agent_id}" --argjson behavior "${behavior_json}" \
            '.behaviors[$id] = $behavior' "${behavior_file}" > "${tmp_file}" && mv "${tmp_file}" "${behavior_file}"
    fi
    
    # Criar workspace
    gatekeeper_create_agent_workspace "${safe_agent_id}" "${safe_agent_role}"
    
    # Log de auditoria com dados mascarados
    local masked_requester=$(mask_sensitive "${requester_id}" "id")
    "${SCRIPT_DIR}/scripts/audit.sh" log "${masked_requester}" "agent_created" "Created agent ${safe_agent_id} with role ${safe_agent_role}"
    
    echo "{\"success\": true, \"agent_id\": \"${safe_agent_id}\", \"role\": \"${safe_agent_role}\"}"
}

# Remover agent e seu behavior
gatekeeper_remove_agent() {
    local requester_id="${1:-}"
    local agent_id="${2:-}"
    
    # Sanitizar inputs
    local safe_requester=$(escape_id "${requester_id}")
    local safe_agent_id=$(escape_id "${agent_id}")
    
    # Verificar permissão do requester
    local requester_role
    requester_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_requester}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    
    if [[ "${requester_role}" != "owner" && "${requester_role}" != "admin" ]]; then
        echo '{"success": false, "error": "permission_denied", "message": "Apenas Owner ou Admin podem remover agents"}'
        return 1
    fi
    
    if [[ -z "${safe_agent_id}" ]]; then
        echo '{"success": false, "error": "missing_agent_id"}'
        return 1
    fi
    
    # Verificar se agent existe e é um agent
    local is_agent
    is_agent=$(sqlite3 "${DB_FILE}" "SELECT is_agent FROM users WHERE id = '${safe_agent_id}' LIMIT 1;" 2>/dev/null)
    
    if [[ "${is_agent}" != "1" ]]; then
        echo '{"success": false, "error": "not_an_agent"}'
        return 1
    fi
    
    # Não permitir remover owner
    local agent_role
    agent_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_agent_id}' LIMIT 1;" 2>/dev/null)
    
    if [[ "${agent_role}" == "owner" ]]; then
        echo '{"success": false, "error": "cannot_remove_owner"}'
        return 1
    fi
    
    # Admin não pode remover outro admin
    if [[ "${requester_role}" == "admin" && "${agent_role}" == "admin" ]]; then
        echo '{"success": false, "error": "admin_cannot_remove_admin"}'
        return 1
    fi
    
    # Remover behavior do agent_behavior.json
    local behavior_file="${CONFIG_DIR}/agent_behavior.json"
    local tmp_file=$(mktemp)
    
    jq --arg id "${safe_agent_id}" 'del(.behaviors[$id])' "${behavior_file}" > "${tmp_file}" 2>/dev/null && mv "${tmp_file}" "${behavior_file}"
    
    # Marcar como inativo (soft delete) com transação
    sqlite3 "${DB_FILE}" "BEGIN TRANSACTION;
        UPDATE users SET status = 'inactive', updated_at = datetime('now') WHERE id = '${safe_agent_id}';
        COMMIT;"
    
    # Log de auditoria
    local masked_requester=$(mask_sensitive "${requester_id}" "id")
    "${SCRIPT_DIR}/scripts/audit.sh" log "${masked_requester}" "agent_removed" "Removed agent ${safe_agent_id}"
    
    echo "{\"success\": true, \"agent_id\": \"${safe_agent_id}\"}"
}

# Atualizar behavior de um agent
gatekeeper_update_agent_behavior() {
    local requester_id="${1:-}"
    local agent_id="${2:-}"
    local behavior_json="${3:-}"
    
    # Sanitizar inputs
    local safe_requester=$(escape_id "${requester_id}")
    local safe_agent_id=$(escape_id "${agent_id}")
    
    # Verificar permissão
    local requester_role
    requester_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_requester}' AND status = 'active' LIMIT 1;" 2>/dev/null || echo "guest")
    
    if [[ "${requester_role}" != "owner" && "${requester_role}" != "admin" ]]; then
        echo '{"success": false, "error": "permission_denied"}'
        return 1
    fi
    
    if [[ -z "${safe_agent_id}" || -z "${behavior_json}" ]]; then
        echo '{"success": false, "error": "missing_parameters"}'
        return 1
    fi
    
    # Validar JSON
    if ! validate_json "${behavior_json}"; then
        echo '{"success": false, "error": "invalid_behavior_json"}'
        return 1
    fi
    
    # Atualizar behavior
    local behavior_file="${CONFIG_DIR}/agent_behavior.json"
    local tmp_file=$(mktemp)
    
    jq --arg id "${safe_agent_id}" --argjson behavior "${behavior_json}" \
        '.behaviors[$id] = $behavior' "${behavior_file}" > "${tmp_file}" && mv "${tmp_file}" "${behavior_file}"
    
    echo "{\"success\": true, \"agent_id\": \"${safe_agent_id}\"}"
}

# Listar todos os agents
gatekeeper_list_agents() {
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object('id', id, 'name', name, 'role', role, 'status', status, 'is_agent', is_agent, 'created_at', created_at)) FROM users WHERE is_agent = 1;" 2>/dev/null || echo '[]'
}

# Obter behavior de um agent específico
gatekeeper_get_agent_behavior() {
    local agent_id="${1:-}"
    local safe_agent_id=$(escape_id "${agent_id}")
    
    local behavior_file="${CONFIG_DIR}/agent_behavior.json"
    
    # Primeiro tentar behavior personalizado do agent
    local behavior
    behavior=$(jq -r ".behaviors.\"${safe_agent_id}\"" "${behavior_file}" 2>/dev/null)
    
    if [[ -z "${behavior}" || "${behavior}" == "null" ]]; then
        # Fallback para behavior do cargo
        local agent_role
        agent_role=$(sqlite3 "${DB_FILE}" "SELECT role FROM users WHERE id = '${safe_agent_id}' LIMIT 1;" 2>/dev/null || echo "agent-specialist")
        local safe_role=$(escape_sql "${agent_role}")
        behavior=$(jq -r ".behaviors.\"${safe_role}\"" "${behavior_file}" 2>/dev/null)
    fi
    
    echo "${behavior}"
}

# ============================================
# CLI
# ============================================

case "${1:-}" in
    check-tool)
        gatekeeper_check_tool "${2}" "${3}" "${4:-}"
        ;;
    check-feature)
        gatekeeper_check_feature "${2}" "${3}"
        ;;
    behavior)
        gatekeeper_get_behavior "${2}"
        ;;
    style)
        gatekeeper_get_style "${2}"
        ;;
    tone)
        gatekeeper_get_tone "${2}"
        ;;
    requires-confirmation)
        gatekeeper_requires_confirmation "${2}" "${3:-guest}"
        ;;
    is-blocked)
        gatekeeper_is_blocked "${2}" "${3:-guest}"
        ;;
    deny-message)
        gatekeeper_deny_message "${2}" "${3:-guest}"
        ;;
    list-tools)
        gatekeeper_list_available_tools "${2:-guest}"
        ;;
    list-features)
        gatekeeper_list_available_features "${2:-guest}"
        ;;
    check-path)
        gatekeeper_check_path "${2}" "${3}" "${4:-read}"
        ;;
    create-workspace)
        gatekeeper_create_agent_workspace "${2}" "${3:-agent-specialist}"
        ;;
    list-workspaces)
        gatekeeper_list_accessible_workspaces "${2}"
        ;;
    create-agent)
        gatekeeper_create_agent "${2}" "${3}" "${4}" "${5:-agent-specialist}" "${6:-}"
        ;;
    remove-agent)
        gatekeeper_remove_agent "${2}" "${3}"
        ;;
    update-behavior)
        gatekeeper_update_agent_behavior "${2}" "${3}" "${4}"
        ;;
    list-agents)
        gatekeeper_list_agents
        ;;
    agent-behavior)
        gatekeeper_get_agent_behavior "${2}"
        ;;
    *)
        echo "Uso: $0 <comando> [argumentos]"
        echo ""
        echo "Comandos de Tools/Features:"
        echo "  check-tool <user_id> <tool_name> [context]  - Verificar se pode usar tool"
        echo "  check-feature <user_id> <feature_name>      - Verificar se pode usar feature"
        echo "  list-tools <role>                           - Listar tools disponíveis"
        echo "  list-features <role>                        - Listar features disponíveis"
        echo ""
        echo "Comandos de Behavior:"
        echo "  behavior <user_id>                          - Obter prompt de comportamento"
        echo "  style <user_id>                             - Obter estilo de conversa"
        echo "  tone <user_id>                              - Obter tom de conversa"
        echo "  deny-message <tool> <role>                  - Mensagem de acesso negado"
        echo ""
        echo "Comandos de Workspace:"
        echo "  check-path <user_id> <path> <read|write|exec> - Verificar acesso a path"
        echo "  create-workspace <agent_id> [role]          - Criar workspace para agent"
        echo "  list-workspaces <user_id>                   - Listar workspaces acessíveis"
        echo ""
        echo "Comandos de Agent Management:"
        echo "  create-agent <requester> <id> <name> [role] [behavior_json] - Criar novo agent"
        echo "  remove-agent <requester> <agent_id>         - Remover agent"
        echo "  update-behavior <requester> <agent_id> <json> - Atualizar behavior"
        echo "  list-agents                                 - Listar todos os agents"
        echo "  agent-behavior <agent_id>                   - Obter behavior do agent"
        echo ""
        echo "Comandos de Segurança:"
        echo "  requires-confirmation <action> [role]       - Verificar se requer confirmação"
        echo "  is-blocked <action> [role]                  - Verificar se ação está bloqueada"
        exit 1
        ;;
esac
