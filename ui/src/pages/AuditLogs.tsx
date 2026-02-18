import { useState, useEffect } from 'react'
import { Search, Filter, Download, RefreshCw, CheckCircle, XCircle, Clock } from 'lucide-react'
import { useAuthStore, mockAuditLogs } from '../hooks/useAuth'

export default function AuditLogs() {
  const { auditLogs, setAuditLogs, currentUser } = useAuthStore()
  const [searchQuery, setSearchQuery] = useState('')
  const [actionFilter, setActionFilter] = useState<string>('all')
  const [successFilter, setSuccessFilter] = useState<string>('all')
  const [dateRange, setDateRange] = useState({ start: '', end: '' })

  useEffect(() => {
    setAuditLogs(mockAuditLogs)
  }, [])

  const filteredLogs = auditLogs.filter(log => {
    const matchesSearch = 
      log.action.toLowerCase().includes(searchQuery.toLowerCase()) ||
      log.actorId.toLowerCase().includes(searchQuery.toLowerCase()) ||
      log.targetId.toLowerCase().includes(searchQuery.toLowerCase())
    const matchesAction = actionFilter === 'all' || log.action === actionFilter
    const matchesSuccess = successFilter === 'all' || 
      (successFilter === 'success' && log.success) ||
      (successFilter === 'failed' && !log.success)
    return matchesSearch && matchesAction && matchesSuccess
  })

  const uniqueActions = [...new Set(auditLogs.map(l => l.action))]

  const formatAction = (action: string): string => {
    const actionMap: Record<string, string> = {
      USER_LOGIN: 'Login',
      USER_LOGOUT: 'Logout',
      ROLE_ASSIGNED: 'Cargo Atribuído',
      ROLE_REVOKED: 'Cargo Revogado',
      DEVICE_PAIRED: 'Dispositivo Pareado',
      PERMISSION_GRANTED: 'Permissão Concedida',
      PERMISSION_REVOKED: 'Permissão Revogada',
      REGISTRATION_APPROVED: 'Registro Aprovado',
      REGISTRATION_REJECTED: 'Registro Rejeitado',
    }
    return actionMap[action] || action
  }

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Logs de Auditoria</h1>
          <p className="text-ink-500 mt-1">Histórico de todas as ações do sistema</p>
        </div>
        <div className="flex items-center gap-2">
          <button className="btn-ghost flex items-center gap-2">
            <RefreshCw className="w-4 h-4" />
            Atualizar
          </button>
          <button className="btn-secondary flex items-center gap-2">
            <Download className="w-4 h-4" />
            Exportar
          </button>
        </div>
      </div>

      {/* Stats */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        <div className="stat-card">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-ink-100">
              <Clock className="w-5 h-5 text-ink-600" />
            </div>
            <div>
              <p className="stat-value">{auditLogs.length}</p>
              <p className="stat-label">Total de Eventos</p>
            </div>
          </div>
        </div>
        <div className="stat-card">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-success/10">
              <CheckCircle className="w-5 h-5 text-success" />
            </div>
            <div>
              <p className="stat-value">{auditLogs.filter(l => l.success).length}</p>
              <p className="stat-label">Sucessos</p>
            </div>
          </div>
        </div>
        <div className="stat-card">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-accent/10">
              <XCircle className="w-5 h-5 text-accent" />
            </div>
            <div>
              <p className="stat-value">{auditLogs.filter(l => !l.success).length}</p>
              <p className="stat-label">Falhas</p>
            </div>
          </div>
        </div>
      </div>

      {/* Filters */}
      <div className="card p-4">
        <div className="flex flex-wrap gap-4">
          <div className="relative flex-1 min-w-[200px]">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-ink-400" />
            <input
              type="text"
              placeholder="Buscar por ação, actor ou target..."
              className="input pl-10"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
            />
          </div>
          <select
            className="input w-48"
            value={actionFilter}
            onChange={(e) => setActionFilter(e.target.value)}
          >
            <option value="all">Todas as ações</option>
            {uniqueActions.map(action => (
              <option key={action} value={action}>{formatAction(action)}</option>
            ))}
          </select>
          <select
            className="input w-32"
            value={successFilter}
            onChange={(e) => setSuccessFilter(e.target.value)}
          >
            <option value="all">Todos</option>
            <option value="success">Sucesso</option>
            <option value="failed">Falha</option>
          </select>
        </div>
      </div>

      {/* Logs Table */}
      <div className="table-container bg-white">
        <table className="table">
          <thead>
            <tr>
              <th>Timestamp</th>
              <th>Ação</th>
              <th>Actor</th>
              <th>Target</th>
              <th>Status</th>
            </tr>
          </thead>
          <tbody>
            {filteredLogs.map((log) => (
              <tr key={log.id}>
                <td>
                  <span className="text-sm text-ink-600">
                    {new Date(log.timestamp).toLocaleString('pt-BR')}
                  </span>
                </td>
                <td>
                  <span className="font-medium text-ink-800">
                    {formatAction(log.action)}
                  </span>
                </td>
                <td>
                  <div>
                    <p className="text-sm font-medium text-ink-700">{log.actorId}</p>
                    <p className="text-xs text-ink-500 capitalize">{log.actorRole}</p>
                  </div>
                </td>
                <td>
                  <div>
                    <p className="text-sm text-ink-700">{log.targetId}</p>
                    <p className="text-xs text-ink-500">{log.targetType}</p>
                  </div>
                </td>
                <td>
                  <span
                    className={`inline-flex items-center gap-1 px-2 py-1 rounded-full text-xs font-medium ${
                      log.success
                        ? 'bg-success/10 text-success'
                        : 'bg-accent/10 text-accent'
                    }`}
                  >
                    {log.success ? (
                      <>
                        <CheckCircle className="w-3 h-3" />
                        Sucesso
                      </>
                    ) : (
                      <>
                        <XCircle className="w-3 h-3" />
                        Falha
                      </>
                    )}
                  </span>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      {/* Pagination */}
      <div className="flex items-center justify-between">
        <p className="text-sm text-ink-500">
          Mostrando {filteredLogs.length} de {auditLogs.length} eventos
        </p>
        <div className="flex items-center gap-2">
          <button className="btn-ghost text-sm">Anterior</button>
          <button className="btn-ghost text-sm">Próximo</button>
        </div>
      </div>
    </div>
  )
}
