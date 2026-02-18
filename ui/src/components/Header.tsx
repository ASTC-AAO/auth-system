import { Bell, Search, LogOut } from 'lucide-react'
import { useAuthStore } from '../hooks/useAuth'

export default function Header() {
  const { currentUser, logout } = useAuthStore()

  return (
    <header className="h-16 bg-white/60 backdrop-blur-sm border-b border-cream-300 flex items-center justify-between px-6">
      {/* Search */}
      <div className="relative w-80">
        <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-ink-400" />
        <input
          type="text"
          placeholder="Buscar usuários, logs..."
          className="input pl-10 text-sm"
        />
      </div>

      {/* Actions */}
      <div className="flex items-center gap-4">
        <button className="relative p-2 rounded-lg hover:bg-ink-100 transition-colors">
          <Bell className="w-5 h-5 text-ink-600" />
          <span className="absolute top-1 right-1 w-2 h-2 bg-accent rounded-full" />
        </button>

        <div className="h-8 w-px bg-cream-300" />

        <button
          onClick={logout}
          className="flex items-center gap-2 text-sm text-ink-600 hover:text-accent transition-colors"
        >
          <LogOut className="w-4 h-4" />
          <span>Sair</span>
        </button>
      </div>
    </header>
  )
}
