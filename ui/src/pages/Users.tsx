import { useState } from 'react'
import { Search, Plus, MoreVertical, Mail, Phone, Shield, Trash2, Edit } from 'lucide-react'
import { useAuthStore, mockUsers, User } from '../hooks/useAuth'
import { useEffect } from 'react'

export default function Users() {
  const { users, setUsers, currentUser } = useAuthStore()
  const [searchQuery, setSearchQuery] = useState('')
  const [roleFilter, setRoleFilter] = useState<string>('all')
  const [selectedUser, setSelectedUser] = useState<User | null>(null)

  useEffect(() => {
    setUsers(mockUsers)
  }, [])

  const filteredUsers = users.filter(user => {
    const matchesSearch = user.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
      user.id.toLowerCase().includes(searchQuery.toLowerCase())
    const matchesRole = roleFilter === 'all' || user.role === roleFilter
    return matchesSearch && matchesRole
  })

  const getRoleBadge = (role: string) => {
    const badges: Record<string, string> = {
      owner: 'badge-owner',
      admin: 'badge-admin',
      moderator: 'badge-moderator',
      member: 'badge-member',
      guest: 'badge-guest',
    }
    return badges[role] || 'badge-guest'
  }

  const getStatusBadge = (status: string) => {
    const styles: Record<string, string> = {
      active: 'bg-success/10 text-success border-success/20',
      suspended: 'bg-accent/10 text-accent border-accent/20',
      pending: 'bg-warning/10 text-warning border-warning/20',
    }
    return `badge ${styles[status] || styles.active}`
  }

  const canModify = (targetUser: User) => {
    if (!currentUser) return false
    // Owner can modify anyone except themselves (for certain actions)
    if (currentUser.role === 'owner') return targetUser.id !== currentUser.id
    // Admin can modify users with lower level, but not other admins
    if (currentUser.role === 'admin') {
      return targetUser.role !== 'owner' && targetUser.role !== 'admin'
    }
    return false
  }

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Usuários</h1>
          <p className="text-ink-500 mt-1">Gerencie usuários e suas permissões</p>
        </div>
        <button className="btn-primary flex items-center gap-2">
          <Plus className="w-4 h-4" />
          Novo Usuário
        </button>
      </div>

      {/* Filters */}
      <div className="card p-4">
        <div className="flex flex-wrap gap-4">
          <div className="relative flex-1 min-w-[200px]">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-ink-400" />
            <input
              type="text"
              placeholder="Buscar por nome ou ID..."
              className="input pl-10"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
            />
          </div>
          <select
            className="input w-40"
            value={roleFilter}
            onChange={(e) => setRoleFilter(e.target.value)}
          >
            <option value="all">Todos os cargos</option>
            <option value="owner">Owner</option>
            <option value="admin">Admin</option>
            <option value="moderator">Moderator</option>
            <option value="member">Member</option>
            <option value="guest">Guest</option>
          </select>
        </div>
      </div>

      {/* Users Table */}
      <div className="table-container bg-white">
        <table className="table">
          <thead>
            <tr>
              <th>Usuário</th>
              <th>Cargo</th>
              <th>Status</th>
              <th>Canais</th>
              <th>Cadastro</th>
              <th className="w-12"></th>
            </tr>
          </thead>
          <tbody>
            {filteredUsers.map((user) => (
              <tr key={user.id} className="cursor-pointer" onClick={() => setSelectedUser(user)}>
                <td>
                  <div className="flex items-center gap-3">
                    <div className="w-10 h-10 rounded-full bg-accent/10 flex items-center justify-center">
                      <span className="text-accent font-medium">
                        {user.name.charAt(0).toUpperCase()}
                      </span>
                    </div>
                    <div>
                      <p className="font-medium text-ink-900">{user.name}</p>
                      <p className="text-xs text-ink-500">{user.id}</p>
                    </div>
                  </div>
                </td>
                <td>
                  <span className={getRoleBadge(user.role)}>{user.role}</span>
                </td>
                <td>
                  <span className={getStatusBadge(user.status)}>{user.status}</span>
                </td>
                <td>
                  <div className="flex items-center gap-1">
                    {user.identities.map((identity) => (
                      <span key={identity.id} className="text-xs bg-ink-100 text-ink-600 px-2 py-1 rounded">
                        {identity.channel}
                      </span>
                    ))}
                  </div>
                </td>
                <td className="text-ink-500 text-sm">
                  {new Date(user.createdAt).toLocaleDateString('pt-BR')}
                </td>
                <td>
                  <button
                    className="p-1 rounded hover:bg-ink-100"
                    onClick={(e) => {
                      e.stopPropagation()
                      // Open menu
                    }}
                  >
                    <MoreVertical className="w-4 h-4 text-ink-400" />
                  </button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      {/* User Detail Modal */}
      {selectedUser && (
        <div className="fixed inset-0 bg-ink-900/50 flex items-center justify-center z-50" onClick={() => setSelectedUser(null)}>
          <div className="card p-6 w-full max-w-lg m-4" onClick={(e) => e.stopPropagation()}>
            <div className="flex items-start justify-between mb-6">
              <div className="flex items-center gap-4">
                <div className="w-16 h-16 rounded-full bg-accent/10 flex items-center justify-center">
                  <span className="text-accent font-medium text-xl">
                    {selectedUser.name.charAt(0).toUpperCase()}
                  </span>
                </div>
                <div>
                  <h3 className="text-lg font-serif font-semibold text-ink-900">
                    {selectedUser.name}
                  </h3>
                  <p className="text-sm text-ink-500">{selectedUser.email || 'Sem email'}</p>
                </div>
              </div>
              <span className={getRoleBadge(selectedUser.role)}>{selectedUser.role}</span>
            </div>

            <div className="space-y-4">
              <div>
                <h4 className="text-sm font-medium text-ink-700 mb-2">Identidades Conectadas</h4>
                <div className="space-y-2">
                  {selectedUser.identities.map((identity) => (
                    <div key={identity.id} className="flex items-center justify-between p-3 bg-cream-50 rounded-lg">
                      <div className="flex items-center gap-2">
                        {identity.channel === 'whatsapp' && <Phone className="w-4 h-4 text-ink-500" />}
                        {identity.channel === 'telegram' && <Send className="w-4 h-4 text-ink-500" />}
                        {identity.channel === 'discord' && <Users className="w-4 h-4 text-ink-500" />}
                        <span className="text-sm text-ink-700">{identity.channelUserId}</span>
                      </div>
                      <div className="flex items-center gap-2">
                        {identity.isPrimary && (
                          <span className="text-xs bg-accent/10 text-accent px-2 py-0.5 rounded">
                            Primário
                          </span>
                        )}
                        {identity.verified && (
                          <span className="text-xs bg-success/10 text-success px-2 py-0.5 rounded">
                            Verificado
                          </span>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              </div>

              {canModify(selectedUser) && (
                <div className="flex gap-2 pt-4 border-t border-cream-200">
                  <button className="btn-secondary flex items-center gap-2">
                    <Edit className="w-4 h-4" />
                    Editar
                  </button>
                  <button className="btn-secondary flex items-center gap-2">
                    <Shield className="w-4 h-4" />
                    Alterar Cargo
                  </button>
                  <button className="btn text-accent hover:bg-accent/10 flex items-center gap-2">
                    <Trash2 className="w-4 h-4" />
                    Remover
                  </button>
                </div>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  )
}

function Send({ className }: { className?: string }) {
  return (
    <svg className={className} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
      <path d="M22 2L11 13M22 2l-7 20-4-9-9-4 20-7z" />
    </svg>
  )
}
