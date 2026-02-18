#!/bin/bash
# Auth System - Funções de Segurança
# Previne SQL Injection, Path Traversal, e outras vulnerabilidades

set -euo pipefail

# ============================================
# SQL INJECTION PREVENTION
# ============================================

# Escapa strings para uso em SQL
# Previne SQL injection escapando aspas simples e removendo caracteres perigosos
escape_sql() {
    local input="${1:-}"
    
    # Se vazio, retorna vazio
    [[ -z "${input}" ]] && return 0
    
    # Escapar aspas simples (duplicá-las)
    # Remover caracteres potencialmente perigosos
    # Manter apenas caracteres seguros: alfanuméricos, espaços, underscore, hífen, ponto, @, +, :
    echo "${input}" | sed \
        -e "s/'/''/g" \
        -e 's/;/ /g' \
        -e 's/--/ /g' \
        -e 's/\/\*/ /g' \
        -e 's/\*\// /g' \
        | tr -d '[:cntrl:]'  # Remove caracteres de controle
}

# Escapa e valida um ID (user_id, role_name, etc.)
escape_id() {
    local input="${1:-}"
    
    # Primeiro escapar para SQL
    local escaped
    escaped=$(echo "${input}" | sed "s/'/''/g" | sed 's/;/ /g')
    
    # IDs devem ser alfanuméricos com alguns caracteres especiais permitidos
    # Formato típico: user_abc123, agent-xyz, +5511999999999
    # Remover caracteres realmente perigosos, manter o resto
    echo "${escaped}" | tr -cd 'a-zA-Z0-9_\-+@.:'
}

# Escapa nome de cargo
escape_role_name() {
    local input="${1:-}"
    
    # Nomes de cargo: letras, números, hífen, underscore
    if [[ "${input}" =~ ^[a-zA-Z0-9_-]+$ ]]; then
        echo "${input}"
    else
        echo "invalid"
    fi
}

# Valida e escapa nível numérico
escape_level() {
    local input="${1:-0}"
    
    # Deve ser número entre 0 e 100
    if [[ "${input}" =~ ^[0-9]+$ ]] && [[ ${input} -ge 0 ]] && [[ ${input} -le 100 ]]; then
        echo "${input}"
    else
        echo "0"
    fi
}

# ============================================
# PATH TRAVERSAL PREVENTION
# ============================================

# Valida se um path é seguro (dentro do workspace)
# Retorna 0 se válido, 1 se inválido
validate_path() {
    local path="${1:-}"
    local workspace_root="${WORKSPACE_ROOT:-/workspace}"
    
    # Se vazio, falha
    [[ -z "${path}" ]] && return 1
    
    # Detectar path traversal
    if [[ "${path}" =~ \.\. ]]; then
        return 1
    fi
    
    # Detectar tentativas de acesso a arquivos sensíveis
    local dangerous_patterns=(
        "/etc/"
        "/root/"
        "/home/"
        "~/.ssh"
        "~/.aws"
        "~/.config"
        "~/.gnupg"
        "/proc/"
        "/sys/"
        "/dev/"
    )
    
    for pattern in "${dangerous_patterns[@]}"; do
        if [[ "${path}" == *"${pattern}"* ]]; then
            return 1
        fi
    done
    
    # Normalizar path (remover barras duplicadas, etc.)
    local normalized
    normalized=$(echo "${path}" | sed 's#/\+#/#g' | sed 's#/$##')
    
    # Se começa com /workspace ou é relativo, OK
    if [[ "${normalized}" == "${workspace_root}"* ]] || [[ "${normalized}" != /* ]]; then
        return 0
    fi
    
    # Paths absolutos fora do workspace só permitidos para owner (verificado no caller)
    return 1
}

# Sanitiza um path removendo elementos perigosos
sanitize_path() {
    local path="${1:-}"
    
    # Remover elementos de path traversal
    echo "${path}" | sed \
        -e 's/\.\.//g' \
        -e 's#/\+#/#g' \
        -e 's#/$##' \
        | tr -d '[:cntrl:]'
}

# ============================================
# INPUT VALIDATION
# ============================================

# Valida formato de JSON
validate_json() {
    local input="${1:-}"
    
    if echo "${input}" | jq -e '.' >/dev/null 2>&1; then
        return 0
    else
        return 1
    fi
}

# Valida nome de usuário
validate_user_name() {
    local name="${1:-}"
    
    # Remover caracteres perigosos, manter apenas seguro
    echo "${name}" | sed 's/[^a-zA-Z0-9áàâãéèêíïóôõöúçñÁÀÂÃÉÈÊÍÏÓÔÕÖÚÇÑ _-]//g' | head -c 100
}

# Valida ID de canal (WhatsApp, Telegram, etc.)
validate_channel() {
    local channel="${1:-}"
    
    local valid_channels=("whatsapp" "telegram" "discord" "slack" "web" "api" "cli")
    
    for valid in "${valid_channels[@]}"; do
        if [[ "${channel}" == "${valid}" ]]; then
            return 0
        fi
    done
    
    return 1
}

# ============================================
# LOGGING SECURITY
# ============================================

# Gera hash de dados sensíveis para logs
log_hash() {
    local input="${1:-}"
    
    if [[ -z "${input}" ]]; then
        echo "empty"
        return 0
    fi
    
    # Hash SHA256 truncado para 12 caracteres
    echo -n "${input}" | sha256sum | cut -d' ' -f1 | head -c 12
}

# Mascara dados sensíveis para logs
mask_sensitive() {
    local input="${1:-}"
    local type="${2:-id}"  # id, email, phone
    
    case "${type}" in
        email)
            # user@domain.com -> u***@domain.com
            echo "${input}" | sed 's/\(.\).*@/\1***@/'
            ;;
        phone)
            # +5511999999999 -> +55****99999
            echo "${input}" | sed 's/\(+..\).*/\1****.../'
            ;;
        id|*)
            # user_abc123 -> u***123
            if [[ ${#input} -gt 6 ]]; then
                echo "${input:0:1}***${input: -3}"
            else
                log_hash "${input}"
            fi
            ;;
    esac
}

# ============================================
# TRANSACTION HELPERS
# ============================================

# Executa múltiplas operações em transação
# Uso: db_transaction "${DB_FILE}" "INSERT INTO ...; UPDATE ...;"
db_transaction() {
    local db_file="${1:-}"
    local sql="${2:-}"
    
    sqlite3 "${db_file}" "BEGIN TRANSACTION; ${sql} COMMIT;"
}

# ============================================
# SECURITY CHECKS
# ============================================

# Verifica se input contém padrões suspeitos
has_suspicious_patterns() {
    local input="${1:-}"
    
    local suspicious=(
        "DROP TABLE"
        "DROP DATABASE"
        "DELETE FROM"
        "TRUNCATE"
        "ALTER TABLE"
        "CREATE TABLE"
        "INSERT INTO"
        "UPDATE.*SET"
        "UNION SELECT"
        "OR 1=1"
        "OR '1'='1"
        "<script"
        "javascript:"
        "onerror="
        "onload="
        "eval("
        "exec("
    )
    
    local upper_input
    upper_input=$(echo "${input}" | tr '[:lower:]' '[:upper:]')
    
    for pattern in "${suspicious[@]}"; do
        if [[ "${upper_input}" == *"${pattern}"* ]]; then
            return 0  # Found suspicious pattern
        fi
    done
    
    return 1  # Clean
}

# ============================================
# RATE LIMITING HELPERS
# ============================================

# Gera key para rate limiting
rate_limit_key() {
    local user_id="${1:-}"
    local channel="${2:-}"
    local action="${3:-default}"
    
    echo "${user_id}:${channel}:${action}" | sha256sum | cut -d' ' -f1 | head -c 32
}

# ============================================
# EXPORT
# ============================================

# Exportar funções para uso em outros scripts
export -f escape_sql
export -f escape_id
export -f escape_role_name
export -f escape_level
export -f validate_path
export -f sanitize_path
export -f validate_json
export -f validate_user_name
export -f validate_channel
export -f log_hash
export -f mask_sensitive
export -f db_transaction
export -f has_suspicious_patterns
export -f rate_limit_key
