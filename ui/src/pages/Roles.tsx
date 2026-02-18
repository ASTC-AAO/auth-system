import { useState } from 'react'
import { Plus, Edit, Trash2, Users, Shield, AlertCircle } from 'lucide-react'
import { useAuthStore, mockRoles } from '../hooks/useAuth'
import { useEffect } from 'react'

export default function Roles() {
  const { roles, setRoles, currentUser } = useAuthStore()
  const [selectedRole, setSelectedRole] = useState<string | null>(null)
  const [showCreateModal, setShowCreateModal] = useState(false)

  useEffect(() => {
    setRoles(mockRoles)
  }, [])

  const isOwner = currentUser?.role === 'owner'

  const getLevelColor = (level: number) => {
    if (level >= 100) return 'text-accent'
    if (level >= 50) return 'text-ink-900'
    if (level >= 25) return 'text-success'
    return 'text-ink-600'
  }

  const canModify = (roleName: string) => {
    if (!currentUser) return false
    if (currentUser.role === 'owner') return roleName !== 'owner'
    if (currentUser.role === 'admin') {
      return roleName !== 'owner' && roleName !== 'admin'
    }
    return false
  }

  const canDelete = (roleName: string) => {
    if (!currentUser) return false
    if (currentUser.role !== 'owner') return false
    return !['owner', 'admin', 'guest'].includes(roleName)
  }

  const selectedRoleData = roles.find(r => r.name === selectedRole)

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Cargos</h1>
          <p className="text-ink-500 mt-1">Gerencie cargos e suas permissões</p>
        </div>
        {isOwner && (
          <button 
            className="btn-primary flex items-center gap-2"
            onClick={() => setShowCreateModal(true)}
          >
            <Plus className="w-4 h-4" />
            Novo Cargo
          </button>
        )}
      </div>

      {/* Roles Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
        {roles.sort((a, b) => b.level - a.level).map((role) => (
          <div
            key={role.name}
            className={`card p-5 cursor-pointer transition-all hover:shadow-md ${
              selectedRole === role.name ? 'ring-2 ring-accent' : ''
            }`}
            onClick={() => setSelectedRole(role.name)}
          >
            <div className="flex items-start justify-between mb-3">
              <div className="flex items-center gap-3">
                <div className={`w-10 h-10 rounded-lg bg-ink-100 flex items-center justify-center`}>
                  <Shield className={`w-5 h-5 ${getLevelColor(role.level)}`} />
                </div>
                <div>
                  <h3 className="font-medium text-ink-900 capitalize">{role.name}</h3>
                  <p className="text-xs text-ink-500">Nível {role.level}</p>
                </div>
              </div>
              {canModify(role.name) && (
                <button className="p-1 rounded hover:bg-ink-100">
                  <Edit className="w-4 h-4 text-ink-400" />
                </button>
              )}
            </div>

            <p className="text-sm text-ink-600 mb-3 line-clamp-2">
              {role.description}
            </p>

            <div className="flex items-center justify-between pt-3 border-t border-cream-200">
              <div className="flex items-center gap-1 text-sm text-ink-500">
                <Users className="w-4 h-4" />
                <span>{role.userCount || 0} usuários</span>
              </div>
              <span className="text-xs text-ink-500">
                {role.permissions.length} permissões
              </span>
            </div>
          </div>
        ))}
      </div>

      {/* Role Detail Panel */}
      {selectedRoleData && (
        <div className="card p-6">
          <div className="flex items-center justify-between mb-6">
            <h2 className="text-lg font-serif font-semibold text-ink-900 capitalize">
              {selectedRoleData.name}
            </h2>
            <div className="flex items-center gap-2">
              {canModify(selectedRoleData.name) && (
                <button className="btn-secondary flex items-center gap-2">
                  <Edit className="w-4 h-4" />
                  Editar
                </button>
              )}
              {canDelete(selectedRoleData.name) && (
                <button className="btn text-accent hover:bg-accent/10 flex items-center gap-2">
                  <Trash2 className="w-4 h-4" />
                  Excluir
                </button>
              )}
            </div>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
            {/* Info */}
            <div className="space-y-4">
              <div>
                <h4 className="text-sm font-medium text-ink-700 mb-1">Descrição</h4>
                <p className="text-ink-600">{selectedRoleData.description}</p>
              </div>
              <div>
                <h4 className="text-sm font-medium text-ink-700 mb-1">Nível de Acesso</h4>
                <div className="flex items-center gap-3">
                  <div className="flex-1 h-3 bg-cream-200 rounded-full overflow-hidden">
                    <div
                      className="h-full bg-accent rounded-full transition-all"
                      style={{ width: `${selectedRoleData.level}%` }}
                    />
                  </div>
                  <span className="text-sm font-medium text-ink-700">
                    {selectedRoleData.level}
                  </span>
                </div>
              </div>
            </div>

            {/* Permissions */}
            <div>
              <h4 className="text-sm font-medium text-ink-700 mb-3">Permissões</h4>
              <div className="flex flex-wrap gap-2">
                {selectedRoleData.permissions.map((perm) => (
                  <span
                    key={perm}
                    className="text-xs bg-cream-200 text-ink-700 px-2 py-1 rounded"
                  >
                    {perm}
                  </span>
                ))}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Hierarchy Notice */}
      <div className="card p-4 bg-warning/5 border-warning/20">
        <div className="flex items-start gap-3">
          <AlertCircle className="w-5 h-5 text-warning flex-shrink-0 mt-0.5" />
          <div>
            <h4 className="font-medium text-ink-800">Regras de Hierarquia</h4>
            <ul className="text-sm text-ink-600 mt-1 space-y-1">
              <li>• Owner não pode ser modificado por ninguém</li>
              <li>• Admins não podem afetar outros Admins</li>
              <li>• Cargo só pode ser atribuído por alguém de nível superior</li>
            </ul>
          </div>
        </div>
      </div>
    </div>
  )
}
