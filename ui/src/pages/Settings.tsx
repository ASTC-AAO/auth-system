import { useState } from 'react'
import { Save, RefreshCw, AlertCircle, Globe, Lock, Bell, Palette } from 'lucide-react'
import { useAuthStore } from '../hooks/useAuth'

interface SettingSection {
  id: string
  title: string
  icon: React.ReactNode
  description: string
}

export default function Settings() {
  const { currentUser } = useAuthStore()
  const [activeSection, setActiveSection] = useState('general')
  const [saved, setSaved] = useState(false)

  const isOwner = currentUser?.role === 'owner'

  const sections: SettingSection[] = [
    { id: 'general', title: 'Geral', icon: <Globe className="w-5 h-5" />, description: 'Configurações básicas do sistema' },
    { id: 'security', title: 'Segurança', icon: <Lock className="w-5 h-5" />, description: 'Autenticação e proteção' },
    { id: 'notifications', title: 'Notificações', icon: <Bell className="w-5 h-5" />, description: 'Alertas e avisos' },
    { id: 'appearance', title: 'Aparência', icon: <Palette className="w-5 h-5" />, description: 'Personalização visual' },
  ]

  const handleSave = () => {
    setSaved(true)
    setTimeout(() => setSaved(false), 2000)
  }

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Configurações</h1>
          <p className="text-ink-500 mt-1">Personalize o sistema de autenticação</p>
        </div>
        <div className="flex items-center gap-2">
          <button className="btn-ghost flex items-center gap-2">
            <RefreshCw className="w-4 h-4" />
            Resetar
          </button>
          <button 
            className={`btn-primary flex items-center gap-2 ${saved ? 'bg-success' : ''}`}
            onClick={handleSave}
          >
            <Save className="w-4 h-4" />
            {saved ? 'Salvo!' : 'Salvar'}
          </button>
        </div>
      </div>

      {/* Warning for non-owners */}
      {!isOwner && (
        <div className="card p-4 bg-warning/5 border-warning/20">
          <div className="flex items-start gap-3">
            <AlertCircle className="w-5 h-5 text-warning flex-shrink-0 mt-0.5" />
            <div>
              <h4 className="font-medium text-ink-800">Acesso Limitado</h4>
              <p className="text-sm text-ink-600 mt-1">
                Apenas o Owner pode modificar configurações do sistema.
              </p>
            </div>
          </div>
        </div>
      )}

      <div className="grid grid-cols-1 lg:grid-cols-4 gap-6">
        {/* Sidebar */}
        <div className="lg:col-span-1">
          <nav className="space-y-1">
            {sections.map((section) => (
              <button
                key={section.id}
                onClick={() => setActiveSection(section.id)}
                className={`w-full flex items-center gap-3 p-3 rounded-lg transition-colors ${
                  activeSection === section.id
                    ? 'bg-accent/10 text-accent'
                    : 'hover:bg-cream-100 text-ink-600'
                }`}
              >
                {section.icon}
                <div className="text-left">
                  <p className="font-medium">{section.title}</p>
                  <p className="text-xs text-ink-500">{section.description}</p>
                </div>
              </button>
            ))}
          </nav>
        </div>

        {/* Content */}
        <div className="lg:col-span-3">
          {activeSection === 'general' && (
            <div className="card p-6 space-y-6">
              <h2 className="text-lg font-serif font-semibold text-ink-900">Configurações Gerais</h2>
              
              {/* System Name */}
              <div>
                <label className="label">Nome do Sistema</label>
                <input type="text" className="input" defaultValue="Auth System" disabled={!isOwner} />
              </div>

              {/* Registration Settings */}
              <div className="pt-4 border-t border-cream-200">
                <h3 className="font-medium text-ink-800 mb-4">Registro de Usuários</h3>
                
                <div className="space-y-4">
                  <label className="flex items-center gap-3">
                    <input type="checkbox" className="w-4 h-4 accent-accent" defaultChecked disabled={!isOwner} />
                    <span className="text-ink-700">Requer aprovação para novos registros</span>
                  </label>
                  
                  <label className="flex items-center gap-3">
                    <input type="checkbox" className="w-4 h-4 accent-accent" disabled={!isOwner} />
                    <span className="text-ink-700">Permitir auto-registro</span>
                  </label>
                </div>
              </div>

              {/* Default Role for New Users */}
              <div>
                <label className="label">Cargo Padrão para Novos Usuários</label>
                <select className="input" disabled={!isOwner}>
                  <option value="member">Member</option>
                  <option value="guest">Guest</option>
                </select>
              </div>

              {/* Guest Behavior */}
              <div>
                <label className="label">Prompt de Comportamento para Guests</label>
                <textarea
                  className="input min-h-[100px]"
                  defaultValue="Você é um assistente para usuários não registrados. Seja útil mas limitado. Sugira que se registrem para acesso completo."
                  disabled={!isOwner}
                />
              </div>
            </div>
          )}

          {activeSection === 'security' && (
            <div className="card p-6 space-y-6">
              <h2 className="text-lg font-serif font-semibold text-ink-900">Segurança</h2>
              
              {/* Pairing Settings */}
              <div className="space-y-4">
                <h3 className="font-medium text-ink-800">Pareamento de Dispositivos</h3>
                
                <div className="grid grid-cols-2 gap-4">
                  <div>
                    <label className="label">Tamanho do Código</label>
                    <input type="number" className="input" defaultValue={6} min={4} max={8} disabled={!isOwner} />
                  </div>
                  <div>
                    <label className="label">Expiração (minutos)</label>
                    <input type="number" className="input" defaultValue={15} min={5} max={60} disabled={!isOwner} />
                  </div>
                </div>

                <div>
                  <label className="label">Máximo de Tentativas</label>
                  <input type="number" className="input w-32" defaultValue={3} min={1} max={10} disabled={!isOwner} />
                </div>
              </div>

              {/* Rate Limits */}
              <div className="pt-4 border-t border-cream-200">
                <h3 className="font-medium text-ink-800 mb-4">Rate Limiting</h3>
                
                <div className="space-y-4">
                  <div className="grid grid-cols-2 gap-4">
                    <div>
                      <label className="label">Mensagens/minuto (Guest)</label>
                      <input type="number" className="input" defaultValue={3} disabled={!isOwner} />
                    </div>
                    <div>
                      <label className="label">Mensagens/hora (Guest)</label>
                      <input type="number" className="input" defaultValue={20} disabled={!isOwner} />
                    </div>
                  </div>

                  <div className="grid grid-cols-2 gap-4">
                    <div>
                      <label className="label">Mensagens/minuto (Member)</label>
                      <input type="number" className="input" defaultValue={10} disabled={!isOwner} />
                    </div>
                    <div>
                      <label className="label">Mensagens/hora (Member)</label>
                      <input type="number" className="input" defaultValue={100} disabled={!isOwner} />
                    </div>
                  </div>
                </div>
              </div>

              {/* Session Settings */}
              <div className="pt-4 border-t border-cream-200">
                <h3 className="font-medium text-ink-800 mb-4">Sessões</h3>
                
                <label className="flex items-center gap-3">
                  <input type="checkbox" className="w-4 h-4 accent-accent" defaultChecked disabled={!isOwner} />
                  <span className="text-ink-700">Invalidar sessões ao remover dispositivo</span>
                </label>
              </div>
            </div>
          )}

          {activeSection === 'notifications' && (
            <div className="card p-6 space-y-6">
              <h2 className="text-lg font-serif font-semibold text-ink-900">Notificações</h2>
              
              <div className="space-y-4">
                <h3 className="font-medium text-ink-800">Eventos</h3>
                
                <div className="space-y-3">
                  {[
                    'Novo registro pendente',
                    'Usuário aprovado/rejeitado',
                    'Cargo alterado',
                    'Dispositivo pareado',
                    'Tentativa de acesso negado',
                  ].map((event) => (
                    <label key={event} className="flex items-center gap-3">
                      <input type="checkbox" className="w-4 h-4 accent-accent" defaultChecked disabled={!isOwner} />
                      <span className="text-ink-700">{event}</span>
                    </label>
                  ))}
                </div>
              </div>

              <div className="pt-4 border-t border-cream-200">
                <h3 className="font-medium text-ink-800 mb-4">Canais de Notificação</h3>
                
                <div className="space-y-3">
                  <label className="flex items-center gap-3">
                    <input type="checkbox" className="w-4 h-4 accent-accent" defaultChecked disabled={!isOwner} />
                    <span className="text-ink-700">DM no canal principal</span>
                  </label>
                  <label className="flex items-center gap-3">
                    <input type="checkbox" className="w-4 h-4 accent-accent" disabled={!isOwner} />
                    <span className="text-ink-700">Email</span>
                  </label>
                </div>
              </div>
            </div>
          )}

          {activeSection === 'appearance' && (
            <div className="card p-6 space-y-6">
              <h2 className="text-lg font-serif font-semibold text-ink-900">Aparência</h2>
              
              <div className="space-y-4">
                <div>
                  <label className="label">Tema</label>
                  <select className="input" disabled={!isOwner}>
                    <option value="warm">Warm (Editorial)</option>
                    <option value="light">Light</option>
                    <option value="dark">Dark</option>
                  </select>
                </div>

                <div>
                  <label className="label">Cor de Destaque</label>
                  <div className="flex items-center gap-3">
                    <input type="color" defaultValue="#c9553d" className="w-10 h-10 rounded cursor-pointer" disabled={!isOwner} />
                    <input type="text" className="input flex-1" defaultValue="#c9553d" disabled={!isOwner} />
                  </div>
                </div>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  )
}
