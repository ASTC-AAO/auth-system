import { useState } from 'react'
import { Key, Check, X, Info, Shield } from 'lucide-react'
import { useAuthStore, mockRoles, mockUsers } from '../hooks/useAuth'
import { useEffect } from 'react'

interface Permission {
  name: string
  description: string
  category: 'owner_only' | 'admin_only' | 'general'
}

const allPermissions: Permission[] = [
  // Owner only
  { name: 'manage_admins', description: 'Criar e remover administradores', category: 'owner_only' },
  { name: 'delete_users', description: 'Excluir usuários permanentemente', category: 'owner_only' },
  { name: 'system_config', description: 'Modificar configurações do sistema', category: 'owner_only' },
  { name: 'view_audit_logs', description: 'Ver logs de auditoria completos', category: 'owner_only' },
  
  // Admin only
  { name: 'manage_roles', description: 'Criar e editar cargos', category: 'admin_only' },
  { name: 'manage_users', description: 'Gerenciar usuários', category: 'admin_only' },
  { name: 'pair_devices', description: 'Aprovar pareamento de dispositivos', category: 'admin_only' },
  { name: 'view_users', description: 'Ver lista de usuários', category: 'admin_only' },
  
  // General
  { name: 'chat', description: 'Conversar livremente com agentes', category: 'general' },
  { name: 'chat_limited', description: 'Conversação limitada (guest)', category: 'general' },
  { name: 'create_task', description: 'Criar novas tarefas', category: 'general' },
  { name: 'view_tasks', description: 'Ver tarefas', category: 'general' },
  { name: 'assign_tasks', description: 'Atribuir tarefas a outros', category: 'general' },
  { name: 'kick', description: 'Expulsar usuários de grupos', category: 'general' },
  { name: 'mute', description: 'Silenciar usuários', category: 'general' },
  { name: 'view_logs', description: 'Ver logs básicos', category: 'general' },
  { name: 'api_access', description: 'Acesso à API externa', category: 'general' },
]

export default function Permissions() {
  const { roles, setRoles, currentUser } = useAuthStore()
  const [selectedRole, setSelectedRole] = useState<string>('member')

  useEffect(() => {
    setRoles(mockRoles)
  }, [])

  const isOwner = currentUser?.role === 'owner'
  const selectedRoleData = roles.find(r => r.name === selectedRole)

  const getCategoryLabel = (category: string) => {
    const labels: Record<string, string> = {
      owner_only: 'Apenas Owner',
      admin_only: 'Apenas Admin',
      general: 'Geral',
    }
    return labels[category] || category
  }

  const getCategoryColor = (category: string) => {
    const colors: Record<string, string> = {
      owner_only: 'bg-accent/10 text-accent border-accent/20',
      admin_only: 'bg-ink-900/10 text-ink-800 border-ink-900/20',
      general: 'bg-cream-200 text-ink-700 border-cream-300',
    }
    return colors[category] || colors.general
  }

  const hasPermission = (permName: string) => {
    if (!selectedRoleData) return false
    if (selectedRoleData.permissions.includes('*')) return true
    return selectedRoleData.permissions.includes(permName)
  }

  const groupedPermissions = allPermissions.reduce((acc, perm) => {
    if (!acc[perm.category]) acc[perm.category] = []
    acc[perm.category].push(perm)
    return acc
  }, {} as Record<string, Permission[]>)

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Permissões</h1>
          <p className="text-ink-500 mt-1">Visualize e gerencie permissões por cargo</p>
        </div>
      </div>

      {/* Warning for non-owners */}
      {!isOwner && (
        <div className="card p-4 bg-warning/5 border-warning/20">
          <div className="flex items-start gap-3">
            <Info className="w-5 h-5 text-warning flex-shrink-0 mt-0.5" />
            <div>
              <h4 className="font-medium text-ink-800">Acesso Limitado</h4>
              <p className="text-sm text-ink-600 mt-1">
                Apenas o Owner pode modificar permissões. Você está visualizando no modo de leitura.
              </p>
            </div>
          </div>
        </div>
      )}

      <div className="grid grid-cols-1 lg:grid-cols-4 gap-6">
        {/* Roles List */}
        <div className="lg:col-span-1">
          <div className="card p-4">
            <h3 className="text-sm font-medium text-ink-700 mb-3">Selecionar Cargo</h3>
            <div className="space-y-1">
              {roles.sort((a, b) => b.level - a.level).map((role) => (
                <button
                  key={role.name}
                  onClick={() => setSelectedRole(role.name)}
                  className={`w-full flex items-center justify-between p-3 rounded-lg transition-colors ${
                    selectedRole === role.name
                      ? 'bg-accent/10 text-accent'
                      : 'hover:bg-cream-100 text-ink-700'
                  }`}
                >
                  <div className="flex items-center gap-2">
                    <Shield className="w-4 h-4" />
                    <span className="capitalize">{role.name}</span>
                  </div>
                  <span className="text-xs opacity-60">Nível {role.level}</span>
                </button>
              ))}
            </div>
          </div>
        </div>

        {/* Permissions Grid */}
        <div className="lg:col-span-3 space-y-6">
          {Object.entries(groupedPermissions).map(([category, perms]) => (
            <div key={category} className="card p-6">
              <div className="flex items-center justify-between mb-4">
                <h3 className="font-serif font-semibold text-ink-900">
                  {getCategoryLabel(category)}
                </h3>
                <span className={`text-xs px-2 py-1 rounded border ${getCategoryColor(category)}`}>
                  {perms.length} permissões
                </span>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                {perms.map((perm) => {
                  const has = hasPermission(perm.name)
                  const canToggle = isOwner && selectedRole !== 'owner'
                  
                  return (
                    <div
                      key={perm.name}
                      className={`flex items-center justify-between p-3 rounded-lg border transition-colors ${
                        has
                          ? 'bg-success/5 border-success/20'
                          : 'bg-cream-50 border-cream-200'
                      }`}
                    >
                      <div className="flex-1 min-w-0">
                        <p className="font-medium text-ink-800 text-sm">{perm.name}</p>
                        <p className="text-xs text-ink-500 truncate">{perm.description}</p>
                      </div>
                      <div className="flex items-center gap-2 ml-3">
                        {canToggle && (
                          <button
                            className={`p-1 rounded transition-colors ${
                              has
                                ? 'text-success hover:bg-success/10'
                                : 'text-ink-400 hover:bg-ink-100'
                            }`}
                          >
                            {has ? (
                              <Check className="w-5 h-5" />
                            ) : (
                              <X className="w-5 h-5" />
                            )}
                          </button>
                        )}
                        {!canToggle && (
                          <span
                            className={`w-6 h-6 rounded-full flex items-center justify-center ${
                              has ? 'bg-success/10 text-success' : 'bg-ink-100 text-ink-400'
                            }`}
                          >
                            {has ? <Check className="w-4 h-4" /> : <X className="w-4 h-4" />}
                          </span>
                        )}
                      </div>
                    </div>
                  )
                })}
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  )
}
