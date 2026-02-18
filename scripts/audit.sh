#!/bin/bash
# Auth System - Auditoria e Logs
# Sistema imutável de logs para rastreabilidade

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${SCRIPT_DIR}/data"
DB_FILE="${DATA_DIR}/users.db"
LOG_FILE="${DATA_DIR}/audit.log"

# ============================================
# LOGGING
# ============================================

# Registrar evento de auditoria
audit_log() {
    local action="${1:-}"
    local actor_id="${2:-}"
    local actor_role="${3:-}"
    local target_id="${4:-}"
    local target_type="${5:-}"
    local details="${6:-}"
    
    local timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    
    # Sanitizar inputs para SQL injection
    action=$(echo "${action}" | sed "s/'/''/g")
    actor_id=$(echo "${actor_id}" | sed "s/'/''/g")
    actor_role=$(echo "${actor_role}" | sed "s/'/''/g")
    target_id=$(echo "${target_id}" | sed "s/'/''/g")
    target_type=$(echo "${target_type}" | sed "s/'/''/g")
    details=$(echo "${details}" | sed "s/'/''/g")
    
    # Inserir no banco
    sqlite3 "${DB_FILE}" "INSERT INTO audit_log (timestamp, action, actor_id, actor_role, target_id, target_type, details, success) 
        VALUES ('${timestamp}', '${action}', '${actor_id}', '${actor_role}', '${target_id}', '${target_type}', '${details}', 1);"
    
    # Também escrever no arquivo de log (append-only)
    echo "${timestamp} | ${action} | ${actor_id} | ${actor_role} | ${target_id} | ${target_type} | ${details}" >> "${LOG_FILE}"
}

# Log de falha/erro
audit_log_failure() {
    local action="${1:-}"
    local actor_id="${2:-}"
    local actor_role="${3:-}"
    local target_id="${4:-}"
    local target_type="${5:-}"
    local details="${6:-}"
    
    local timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    
    # Sanitizar
    action=$(echo "${action}" | sed "s/'/''/g")
    actor_id=$(echo "${actor_id}" | sed "s/'/''/g")
    actor_role=$(echo "${actor_role}" | sed "s/'/''/g")
    target_id=$(echo "${target_id}" | sed "s/'/''/g")
    target_type=$(echo "${target_type}" | sed "s/'/''/g")
    details=$(echo "${details}" | sed "s/'/''/g")
    
    sqlite3 "${DB_FILE}" "INSERT INTO audit_log (timestamp, action, actor_id, actor_role, target_id, target_type, details, success) 
        VALUES ('${timestamp}', '${action}', '${actor_id}', '${actor_role}', '${target_id}', '${target_type}', '${details}', 0);"
    
    echo "${timestamp} | FAILED | ${action} | ${actor_id} | ${target_id} | ${details}" >> "${LOG_FILE}"
}

# ============================================
# CONSULTAS
# ============================================

# Obter logs com filtros
audit_get_logs() {
    local limit="${1:-100}"
    local offset="${2:-0}"
    local action_filter="${3:-}"
    local actor_filter="${4:-}"
    
    local where_clause="1=1"
    
    if [[ -n "${action_filter}" ]]; then
        where_clause="${where_clause} AND action = '${action_filter}'"
    fi
    
    if [[ -n "${actor_filter}" ]]; then
        where_clause="${where_clause} AND actor_id = '${actor_filter}'"
    fi
    
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object(
        'id', id,
        'timestamp', timestamp,
        'action', action,
        'actor_id', actor_id,
        'actor_role', actor_role,
        'target_id', target_id,
        'target_type', target_type,
        'details', details,
        'success', success
    )) FROM (
        SELECT * FROM audit_log 
        WHERE ${where_clause}
        ORDER BY timestamp DESC 
        LIMIT ${limit} OFFSET ${offset}
    );" 2>/dev/null || echo '[]'
}

# Obter logs de um usuário específico
audit_get_user_logs() {
    local user_id="${1:-}"
    local limit="${2:-50}"
    
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object(
        'id', id,
        'timestamp', timestamp,
        'action', action,
        'actor_id', actor_id,
        'actor_role', actor_role,
        'target_id', target_id,
        'target_type', target_type,
        'details', details,
        'success', success
    )) FROM (
        SELECT * FROM audit_log 
        WHERE actor_id = '${user_id}' OR target_id = '${user_id}'
        ORDER BY timestamp DESC 
        LIMIT ${limit}
    );" 2>/dev/null || echo '[]'
}

# Obter estatísticas de auditoria
audit_stats() {
    local since="${1:-$(date -u -d '-7 days' +"%Y-%m-%d")}"
    
    sqlite3 "${DB_FILE}" "SELECT json_object(
        'total_events', (SELECT COUNT(*) FROM audit_log WHERE timestamp >= '${since}'),
        'successful_events', (SELECT COUNT(*) FROM audit_log WHERE timestamp >= '${since}' AND success = 1),
        'failed_events', (SELECT COUNT(*) FROM audit_log WHERE timestamp >= '${since}' AND success = 0),
        'unique_actors', (SELECT COUNT(DISTINCT actor_id) FROM audit_log WHERE timestamp >= '${since}'),
        'top_actions', (
            SELECT json_group_array(json_object('action', action, 'count', cnt))
            FROM (
                SELECT action, COUNT(*) as cnt 
                FROM audit_log 
                WHERE timestamp >= '${since}'
                GROUP BY action 
                ORDER BY cnt DESC 
                LIMIT 10
            )
        ),
        'events_by_day', (
            SELECT json_group_array(json_object('date', date(timestamp), 'count', cnt))
            FROM (
                SELECT date(timestamp) as date(timestamp), COUNT(*) as cnt 
                FROM audit_log 
                WHERE timestamp >= '${since}'
                GROUP BY date(timestamp) 
                ORDER BY date(timestamp) DESC 
                LIMIT 30
            )
        )
    );" 2>/dev/null
}

# ============================================
# EXPORTAÇÃO
# ============================================

# Exportar logs para JSON
audit_export_json() {
    local output_file="${1:-${DATA_DIR}/audit_export_$(date +%Y%m%d_%H%M%S).json}"
    
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object(
        'id', id,
        'timestamp', timestamp,
        'action', action,
        'actor_id', actor_id,
        'actor_role', actor_role,
        'target_id', target_id,
        'target_type', target_type,
        'details', details,
        'success', success
    )) FROM audit_log ORDER BY timestamp DESC;" > "${output_file}"
    
    echo "{\"success\": true, \"file\": \"${output_file}\"}"
}

# Exportar logs para CSV
audit_export_csv() {
    local output_file="${1:-${DATA_DIR}/audit_export_$(date +%Y%m%d_%H%M%S).csv}"
    
    echo "timestamp,action,actor_id,actor_role,target_id,target_type,details,success" > "${output_file}"
    sqlite3 -csv "${DB_FILE}" "SELECT timestamp, action, actor_id, actor_role, target_id, target_type, details, success FROM audit_log ORDER BY timestamp DESC;" >> "${output_file}"
    
    echo "{\"success\": true, \"file\": \"${output_file}\"}"
}

# ============================================
# LIMPEZA (APENAS OWNER)
# ============================================

# Arquivar logs antigos
audit_archive_old() {
    local actor_id="${1:-}"
    local days="${2:-90}"
    
    # Verificar se é owner
    local actor_level
    actor_level=$(sqlite3 "${DB_FILE}" "SELECT level FROM users WHERE id = '${actor_id}' LIMIT 1;" 2>/dev/null || echo "0")
    
    if [[ ${actor_level} -lt 100 ]]; then
        echo '{"success": false, "error": "only_owner_can_archive_logs"}'
        return 1
    fi
    
    local cutoff_date=$(date -u -d "-${days} days" +"%Y-%m-%d")
    local archive_file="${DATA_DIR}/audit_archive_${cutoff_date}.json"
    
    # Exportar logs antigos
    sqlite3 "${DB_FILE}" "SELECT json_group_array(json_object(
        'id', id, 'timestamp', timestamp, 'action', action,
        'actor_id', actor_id, 'actor_role', actor_role,
        'target_id', target_id, 'target_type', target_type,
        'details', details, 'success', success
    )) FROM audit_log WHERE date(timestamp) < '${cutoff_date}';" > "${archive_file}"
    
    # Remover do banco
    sqlite3 "${DB_FILE}" "DELETE FROM audit_log WHERE date(timestamp) < '${cutoff_date}';"
    
    echo "{\"success\": true, \"archived_file\": \"${archive_file}\"}"
}

# ============================================
# CLI
# ============================================

# Executar CLI apenas se o script foi chamado diretamente (não via source)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    case "${1:-}" in
        log)
            shift
            audit_log "$@"
            ;;
        log-failure)
            shift
            audit_log_failure "$@"
            ;;
        get)
            audit_get_logs "${2:-100}" "${3:-0}" "${4:-}" "${5:-}"
            ;;
        get-user)
            audit_get_user_logs "${2}" "${3:-50}"
            ;;
        stats)
            audit_stats "${2:-}"
            ;;
        export-json)
            audit_export_json "${2:-}"
            ;;
        export-csv)
            audit_export_csv "${2:-}"
            ;;
        archive)
            audit_archive_old "${2}" "${3:-90}"
            ;;
        *)
            echo "Uso: $0 {log|log-failure|get|get-user|stats|export-json|export-csv|archive}"
            exit 1
            ;;
    esac
fi
