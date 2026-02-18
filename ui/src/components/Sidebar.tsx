import { NavLink } from 'react-router-dom'
import { 
  LayoutDashboard, 
  Users, 
  Bot,
  Shield, 
  Key, 
  Folder,
  FileText, 
  Settings,
  Lock
} from 'lucide-react'
import { useAuthStore } from '../hooks/useAuth'

export default function Sidebar() {
  const { currentUser } = useAuthStore()
  const isOwner = currentUser?.role === 'owner'
  const isAdmin = currentUser?.role === 'admin' || isOwner

  const links = [
    { to: '/', icon: LayoutDashboard, label: 'Dashboard' },
    { to: '/users', icon: Users, label: 'Usuários', show: isAdmin },
    { to: '/agents', icon: Bot, label: 'Agentes', show: isAdmin },
    { to: '/roles', icon: Shield, label: 'Cargos', show: isAdmin },
    { to: '/permissions', icon: Key, label: 'Permissões', show: isOwner },
    { to: '/workspaces', icon: Folder, label: 'Workspaces', show: isAdmin },
    { to: '/audit', icon: FileText, label: 'Auditoria', show: isAdmin },
    { to: '/settings', icon: Settings, label: 'Configurações', show: isOwner },
  ]

  return (
    <aside className="w-64 bg-white/80 backdrop-blur-sm border-r border-cream-300 flex flex-col">
      {/* Logo */}
      <div className="p-6 border-b border-cream-200">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-accent/10 flex items-center justify-center">
            <Lock className="w-5 h-5 text-accent" />
          </div>
          <div>
            <h1 className="font-serif font-bold text-ink-900">Auth System</h1>
            <p className="text-xs text-ink-500">Painel de Administração</p>
          </div>
        </div>
      </div>

      {/* Navigation */}
      <nav className="flex-1 p-4 space-y-1">
        {links.filter(l => l.show !== false).map((link) => (
          <NavLink
            key={link.to}
            to={link.to}
            end={link.to === '/'}
            className={({ isActive }) =>
              `sidebar-link ${isActive ? 'active' : ''}`
            }
          >
            <link.icon className="w-5 h-5" />
            <span>{link.label}</span>
          </NavLink>
        ))}
      </nav>

      {/* User info */}
      <div className="p-4 border-t border-cream-200">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-full bg-accent/10 flex items-center justify-center">
            <span className="text-accent font-medium">
              {currentUser?.name?.charAt(0).toUpperCase() || 'U'}
            </span>
          </div>
          <div className="flex-1 min-w-0">
            <p className="text-sm font-medium text-ink-900 truncate">
              {currentUser?.name}
            </p>
            <p className="text-xs text-ink-500 capitalize">
              {currentUser?.role}
            </p>
          </div>
        </div>
      </div>
    </aside>
  )
}
