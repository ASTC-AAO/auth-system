import { useState } from 'react'
import { Lock, User, AlertCircle, Eye, EyeOff } from 'lucide-react'
import { useAuthStore, mockUsers } from '../hooks/useAuth'

export default function Login() {
  const { login } = useAuthStore()
  const [userId, setUserId] = useState('')
  const [error, setError] = useState('')
  const [showDemo, setShowDemo] = useState(false)

  const handleLogin = (e: React.FormEvent) => {
    e.preventDefault()
    setError('')

    if (!userId.trim()) {
      setError('Informe seu ID de usuário')
      return
    }

    // Find user in mock data
    const user = mockUsers.find(u => u.id === userId || u.email === userId)
    
    if (!user) {
      setError('Usuário não encontrado')
      return
    }

    if (user.role === 'guest') {
      setError('Guests não têm acesso ao painel administrativo')
      return
    }

    login(user)
  }

  const handleDemoLogin = (role: 'owner' | 'admin') => {
    const user = mockUsers.find(u => u.role === role)
    if (user) login(user)
  }

  return (
    <div className="min-h-screen bg-cream-100 flex items-center justify-center p-4">
      {/* Background Pattern */}
      <div className="absolute inset-0 opacity-30" style={{
        backgroundImage: `
          linear-gradient(to right, rgba(200, 200, 200, 0.15) 1px, transparent 1px),
          linear-gradient(to bottom, rgba(200, 200, 200, 0.15) 1px, transparent 1px)
        `,
        backgroundSize: '32px 32px',
      }} />

      <div className="relative w-full max-w-md">
        {/* Logo */}
        <div className="text-center mb-8">
          <div className="inline-flex items-center justify-center w-16 h-16 rounded-2xl bg-accent/10 mb-4">
            <Lock className="w-8 h-8 text-accent" />
          </div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Auth System</h1>
          <p className="text-ink-500 mt-2">Painel de Administração</p>
        </div>

        {/* Login Card */}
        <div className="card p-8">
          <form onSubmit={handleLogin} className="space-y-5">
            <div>
              <label className="label">ID de Usuário ou Email</label>
              <div className="relative">
                <User className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-ink-400" />
                <input
                  type="text"
                  className="input pl-10"
                  placeholder="Ex: owner_001 ou owner@example.com"
                  value={userId}
                  onChange={(e) => setUserId(e.target.value)}
                />
              </div>
            </div>

            {error && (
              <div className="flex items-center gap-2 text-sm text-accent bg-accent/10 p-3 rounded-lg">
                <AlertCircle className="w-4 h-4 flex-shrink-0" />
                <span>{error}</span>
              </div>
            )}

            <button type="submit" className="btn-primary w-full">
              Entrar
            </button>
          </form>

          {/* Demo Access */}
          <div className="mt-6 pt-6 border-t border-cream-200">
            <button
              type="button"
              className="flex items-center justify-center gap-2 text-sm text-ink-500 hover:text-ink-700 w-full"
              onClick={() => setShowDemo(!showDemo)}
            >
              {showDemo ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
              {showDemo ? 'Ocultar' : 'Mostrar'} acesso demo
            </button>

            {showDemo && (
              <div className="mt-4 space-y-2">
                <p className="text-xs text-ink-500 text-center mb-3">
                  Selecione um perfil para testar o painel
                </p>
                <button
                  type="button"
                  className="btn-secondary w-full flex items-center justify-between"
                  onClick={() => handleDemoLogin('owner')}
                >
                  <span>Entrar como Owner</span>
                  <span className="badge-owner text-xs">Nível 100</span>
                </button>
                <button
                  type="button"
                  className="btn-secondary w-full flex items-center justify-between"
                  onClick={() => handleDemoLogin('admin')}
                >
                  <span>Entrar como Admin</span>
                  <span className="badge-admin text-xs">Nível 50</span>
                </button>
              </div>
            )}
          </div>
        </div>

        {/* Footer */}
        <p className="text-center text-sm text-ink-500 mt-6">
          Auth System v1.0.0 —{' '}
          <a href="#" className="text-accent hover:underline">
            Documentação
          </a>
        </p>
      </div>
    </div>
  )
}
