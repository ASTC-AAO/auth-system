#!/bin/bash
# Auth System - Inicialização
# Cria estrutura de banco de dados e configurações iniciais
# VERSÃO SEGURA - Com proteção contra SQL Injection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
CONFIG_DIR="${SCRIPT_DIR}/config"
DB_FILE="${DATA_DIR}/users.db"

# Importar funções de segurança
source "${SCRIPT_DIR}/scripts/security.sh"

# Criar diretórios se não existirem
mkdir -p "${DATA_DIR}"
mkdir -p "${CONFIG_DIR}"

# Inicializar banco de dados SQLite
init_database() {
    sqlite3 "${DB_FILE}" <<'EOF'
-- Tabela de usuários
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    level INTEGER DEFAULT 0,
    role TEXT DEFAULT 'guest',
    status TEXT DEFAULT 'active',
    is_agent INTEGER DEFAULT 0,
    created_at TEXT DEFAULT (datetime('now')),
    updated_at TEXT DEFAULT (datetime('now')),
    metadata TEXT DEFAULT '{}'
);

-- Tabela de identidades (canais/dispositivos)
CREATE TABLE IF NOT EXISTS identities (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id TEXT NOT NULL,
    channel TEXT NOT NULL,
    channel_user_id TEXT NOT NULL,
    is_primary INTEGER DEFAULT 0,
    verified INTEGER DEFAULT 0,
    created_at TEXT DEFAULT (datetime('now')),
    UNIQUE(channel, channel_user_id),
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

-- Tabela de cargos (fixos + customizados)
CREATE TABLE IF NOT EXISTS roles (
    name TEXT PRIMARY KEY,
    level INTEGER NOT NULL,
    permissions TEXT DEFAULT '[]',
    description TEXT,
    is_fixed INTEGER DEFAULT 0,
    color TEXT DEFAULT '#6b7280',
    created_at TEXT DEFAULT (datetime('now')),
    created_by TEXT
);

-- Tabela de códigos de pareamento
CREATE TABLE IF NOT EXISTS pairing_codes (
    code TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    channel TEXT NOT NULL,
    created_at TEXT DEFAULT (datetime('now')),
    expires_at TEXT NOT NULL,
    used INTEGER DEFAULT 0,
    attempts INTEGER DEFAULT 0,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

-- Tabela de logs de auditoria
CREATE TABLE IF NOT EXISTS audit_log (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    timestamp TEXT DEFAULT (datetime('now')),
    action TEXT NOT NULL,
    actor_id TEXT,
    actor_role TEXT,
    target_id TEXT,
    target_type TEXT,
    details TEXT,
    ip_address TEXT,
    success INTEGER DEFAULT 1
);

-- Tabela de registros pendentes
CREATE TABLE IF NOT EXISTS pending_registrations (
    id TEXT PRIMARY KEY,
    channel TEXT NOT NULL,
    channel_user_id TEXT NOT NULL,
    data TEXT NOT NULL,
    created_at TEXT DEFAULT (datetime('now')),
    status TEXT DEFAULT 'pending'
);

-- Tabela de configurações
CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    updated_at TEXT DEFAULT (datetime('now')),
    updated_by TEXT
);

-- Tabela de rate limits
CREATE TABLE IF NOT EXISTS rate_limits (
    user_id TEXT NOT NULL,
    channel TEXT NOT NULL,
    minute_count INTEGER DEFAULT 0,
    hour_count INTEGER DEFAULT 0,
    minute_reset TEXT,
    hour_reset TEXT,
    PRIMARY KEY (user_id, channel)
);

-- Índices
CREATE INDEX IF NOT EXISTS idx_identities_user ON identities(user_id);
CREATE INDEX IF NOT EXISTS idx_identities_channel ON identities(channel, channel_user_id);
CREATE INDEX IF NOT EXISTS idx_audit_timestamp ON audit_log(timestamp);
CREATE INDEX IF NOT EXISTS idx_audit_actor ON audit_log(actor_id);
CREATE INDEX IF NOT EXISTS idx_pairing_user ON pairing_codes(user_id);
CREATE INDEX IF NOT EXISTS idx_pending_status ON pending_registrations(status);
EOF

    echo "✓ Banco de dados inicializado: ${DB_FILE}"
}

# Carregar configurações padrão
load_default_config() {
    local config_file="${CONFIG_DIR}/default.json"
    
    if [[ ! -f "${config_file}" ]]; then
        echo "✗ Arquivo de configuração padrão não encontrado"
        exit 1
    fi
    
    # Extrair owner_id do ambiente ou config
    local owner_id="${OWNER_ID:-}"
    
    if [[ -n "${owner_id}" ]]; then
        # Sanitizar owner_id para prevenir SQL injection
        local safe_owner_id=$(escape_id "${owner_id}")
        
        # Criar usuário owner
        sqlite3 "${DB_FILE}" "INSERT OR IGNORE INTO users (id, name, level, role, status) VALUES ('${safe_owner_id}', 'Owner', 100, 'owner', 'active');"
        echo "✓ Owner configurado: ${safe_owner_id}"
    fi
    
    # Inserir cargos padrão (fixos)
    sqlite3 "${DB_FILE}" <<EOF
INSERT OR IGNORE INTO roles (name, level, permissions, description, is_fixed) VALUES 
    ('owner', 100, '["*"]', 'Proprietário do sistema - Acesso total', 1),
    ('admin', 50, '["manage_users","manage_roles","manage_agents","view_audit_logs","pair_devices"]', 'Administrador - Gerencia usuários e agents', 1),
    ('guest', 0, '["chat_limited"]', 'Visitante - Acesso restrito', 1);
EOF
    
    echo "✓ Cargos padrão carregados (owner, admin, guest)"
    
    # Sincronizar roles customizadas do banco para os JSONs
    sync_roles_to_json
    
    # Carregar configurações JSON para tabela settings
    local guest_behavior
    guest_behavior=$(jq -r '.default_roles.guest.behavior_prompt' "${config_file}" | sed "s/'/''/g")
    sqlite3 "${DB_FILE}" "INSERT OR REPLACE INTO settings (key, value) VALUES ('guest_behavior_prompt', '${guest_behavior}');"
    
    echo "✓ Configurações carregadas"
}

# Sincronizar roles do banco para os JSONs
sync_roles_to_json() {
    # Criar diretório de configs se não existir
    mkdir -p "${CONFIG_DIR}"
    
    # Obter todas as roles do banco
    local roles_json
    roles_json=$(sqlite3 "${DB_FILE}" "SELECT json_group_object(
        name,
        json_object(
            'level', level,
            'permissions', permissions,
            'description', description,
            'is_fixed', is_fixed,
            'color', color
        )
    ) FROM roles;")
    
    if [[ -z "${roles_json}" || "${roles_json}" == "null" ]]; then
        return 0
    fi
    
    # Atualizar agent_behavior.json - adicionar behaviors para novas roles
    local behavior_file="${CONFIG_DIR}/agent_behavior.json"
    if [[ -f "${behavior_file}" ]]; then
        # Para cada role no banco, garantir que existe behavior
        local role_names
        role_names=$(sqlite3 "${DB_FILE}" "SELECT name FROM roles;")
        
        while IFS= read -r role_name; do
            [[ -z "${role_name}" ]] && continue
            
            # Verificar se behavior já existe
            local has_behavior
            has_behavior=$(jq -r --arg role "${role_name}" '.behaviors | has($role)' "${behavior_file}" 2>/dev/null)
            
            if [[ "${has_behavior}" != "true" ]]; then
                # Criar behavior padrão para a nova role
                local tmp_file=$(mktemp)
                jq --arg role "${role_name}" \
                    '.behaviors[$role] = {
                        "tone": "neutral",
                        "prompt": "Você está conversando com um usuário com cargo '"${role_name}"'.",
                        "style": {
                            "greeting": "Olá! Como posso ajudar?",
                            "formality": "média",
                            "verbosity": "normal",
                            "proactivity": "médio"
                        }
                    }' "${behavior_file}" > "${tmp_file}" && mv "${tmp_file}" "${behavior_file}"
            fi
        done <<< "${role_names}"
    fi
    
    # Atualizar workspace_rules.json - adicionar paths para novas roles
    local workspace_file="${CONFIG_DIR}/workspace_rules.json"
    if [[ -f "${workspace_file}" ]]; then
        local role_names
        role_names=$(sqlite3 "${DB_FILE}" "SELECT name FROM roles;")
        
        while IFS= read -r role_name; do
            [[ -z "${role_name}" ]] && continue
            
            local has_role
            has_role=$(jq -r --arg role "${role_name}" '.roles | has($role)' "${workspace_file}" 2>/dev/null)
            
            if [[ "${has_role}" != "true" ]]; then
                # Criar workspace rules padrão
                local tmp_file=$(mktemp)
                jq --arg role "${role_name}" \
                    '.roles[$role] = {
                        "read": [],
                        "write": [],
                        "exec": [],
                        "forbidden": ["/config", "/data"]
                    }' "${workspace_file}" > "${tmp_file}" && mv "${tmp_file}" "${workspace_file}"
            fi
        done <<< "${role_names}"
    fi
    
    # Atualizar tool_permissions.json - não adiciona automaticamente
    # Tools devem ser configuradas manualmente por segurança
    
    echo "✓ Roles sincronizadas com JSONs"
}

# Verificar dependências
check_dependencies() {
    local missing=()
    
    command -v sqlite3 >/dev/null 2>&1 || missing+=("sqlite3")
    command -v jq >/dev/null 2>&1 || missing+=("jq")
    command -v openssl >/dev/null 2>&1 || missing+=("openssl")
    
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo "✗ Dependências faltando: ${missing[*]}"
        echo "  Instale com: sudo apt install ${missing[*]}"
        exit 1
    fi
    
    echo "✓ Dependências verificadas"
}

# Criar arquivos de log
create_log_files() {
    touch "${DATA_DIR}/audit.log"
    chmod 600 "${DATA_DIR}/audit.log"
    echo "✓ Arquivos de log criados"
}

# Main
main() {
    echo "=== Auth System - Inicialização ==="
    echo ""
    
    check_dependencies
    init_database
    load_default_config
    create_log_files
    
    echo ""
    echo "=== Inicialização completa ==="
    echo ""
    echo "Próximos passos:"
    echo "  1. Configure OWNER_ID no ambiente ou edite ${CONFIG_DIR}/default.json"
    echo "  2. Execute: ./scripts/auth.sh set-owner <user_id>"
    echo "  3. Inicie o painel UI: cd ui && npm install && npm run dev"
}

main "$@"
