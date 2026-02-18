import { Users, Shield, Activity, AlertCircle } from 'lucide-react'
import { useAuthStore, mockUsers, mockRoles, mockAuditLogs } from '../hooks/useAuth'
import { useEffect } from 'react'

export default function Dashboard() {
  const { users, roles, auditLogs, setUsers, setRoles, setAuditLogs } = useAuthStore()

  useEffect(() => {
    // Load mock data
    setUsers(mockUsers)
    setRoles(mockRoles)
    setAuditLogs(mockAuditLogs)
  }, [])

  const stats = [
    {
      label: 'Usuários Totais',
      value: users.length,
      icon: Users,
      color: 'text-accent',
      bg: 'bg-accent/10',
    },
    {
      label: 'Cargos Ativos',
      value: roles.length,
      icon: Shield,
      color: 'text-success',
      bg: 'bg-success/10',
    },
    {
      label: 'Eventos (7 dias)',
      value: auditLogs.length,
      icon: Activity,
      color: 'text-ink-600',
      bg: 'bg-ink-100',
    },
    {
      label: 'Pendentes',
      value: users.filter(u => u.status === 'pending').length,
      icon: AlertCircle,
      color: 'text-warning',
      bg: 'bg-warning/10',
    },
  ]

  const recentActivity = auditLogs.slice(0, 5)

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Dashboard</h1>
          <p className="text-ink-500 mt-1">Visão geral do sistema de autenticação</p>
        </div>
        <div className="text-sm text-ink-500">
          Última atualização: {new Date().toLocaleString('pt-BR')}
        </div>
      </div>

      {/* Stats Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-4">
        {stats.map((stat) => (
          <div key={stat.label} className="stat-card">
            <div className="flex items-start justify-between">
              <div>
                <p className="stat-value">{stat.value}</p>
                <p className="stat-label">{stat.label}</p>
              </div>
              <div className={`p-2 rounded-lg ${stat.bg}`}>
                <stat.icon className={`w-5 h-5 ${stat.color}`} />
              </div>
            </div>
          </div>
        ))}
      </div>

      {/* Two Column Layout */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        {/* Users by Role */}
        <div className="card p-6">
          <h2 className="text-lg font-serif font-semibold text-ink-900 mb-4">
            Usuários por Cargo
          </h2>
          <div className="space-y-3">
            {roles.map((role) => {
              const count = users.filter(u => u.role === role.name).length
              const percentage = users.length > 0 ? (count / users.length) * 100 : 0
              
              return (
                <div key={role.name}>
                  <div className="flex items-center justify-between text-sm mb-1">
                    <span className="text-ink-700 capitalize">{role.name}</span>
                    <span className="text-ink-500">{count}</span>
                  </div>
                  <div className="h-2 bg-cream-200 rounded-full overflow-hidden">
                    <div
                      className="h-full bg-accent rounded-full transition-all duration-500"
                      style={{ width: `${percentage}%` }}
                    />
                  </div>
                </div>
              )
            })}
          </div>
        </div>

        {/* Recent Activity */}
        <div className="card p-6">
          <h2 className="text-lg font-serif font-semibold text-ink-900 mb-4">
            Atividade Recente
          </h2>
          <div className="space-y-3">
            {recentActivity.map((log) => (
              <div
                key={log.id}
                className="flex items-center gap-3 p-3 rounded-lg bg-cream-50"
              >
                <div
                  className={`w-2 h-2 rounded-full ${
                    log.success ? 'bg-success' : 'bg-accent'
                  }`}
                />
                <div className="flex-1 min-w-0">
                  <p className="text-sm font-medium text-ink-800">
                    {formatAction(log.action)}
                  </p>
                  <p className="text-xs text-ink-500">
                    {new Date(log.timestamp).toLocaleString('pt-BR')}
                  </p>
                </div>
                <span className="badge-guest text-xs">
                  {log.actorRole}
                </span>
              </div>
            ))}
          </div>
        </div>
      </div>

      {/* Quick Actions */}
      <div className="card p-6">
        <h2 className="text-lg font-serif font-semibold text-ink-900 mb-4">
          Ações Rápidas
        </h2>
        <div className="flex flex-wrap gap-3">
          <button className="btn-primary">Novo Usuário</button>
          <button className="btn-secondary">Ver Registros Pendentes</button>
          <button className="btn-secondary">Exportar Logs</button>
        </div>
      </div>
    </div>
  )
}

function formatAction(action: string): string {
  const actionMap: Record<string, string> = {
    USER_LOGIN: 'Login de usuário',
    USER_LOGOUT: 'Logout de usuário',
    ROLE_ASSIGNED: 'Cargo atribuído',
    ROLE_REVOKED: 'Cargo revogado',
    DEVICE_PAIRED: 'Dispositivo pareado',
    PERMISSION_GRANTED: 'Permissão concedida',
    PERMISSION_REVOKED: 'Permissão revogada',
    REGISTRATION_APPROVED: 'Registro aprovado',
    REGISTRATION_REJECTED: 'Registro rejeitado',
  }
  return actionMap[action] || action
}
