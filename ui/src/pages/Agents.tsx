import { useState, useEffect } from 'react'
import { Bot, Plus, Trash2, Edit, Play, Pause, Settings, Brain, MessageSquare, Loader2, AlertCircle, CheckCircle, RefreshCw } from 'lucide-react'
import { useAuthStore } from '../hooks/useAuth'
import { listAgents, createAgent as apiCreateAgent, removeAgent as apiRemoveAgent, type Agent, type CreateAgentParams } from '../lib/api'

export default function Agents() {
  const { currentUser } = useAuthStore()
  const [agents, setAgents] = useState<Agent[]>([])
  const [selectedAgent, setSelectedAgent] = useState<Agent | null>(null)
  const [showCreator, setShowCreator] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [success, setSuccess] = useState<string | null>(null)

  const isOwner = currentUser?.role === 'owner'
  const isAdmin = currentUser?.role === 'admin' || isOwner

  // Carregar agents ao montar
  useEffect(() => {
    loadAgents()
  }, [])

  const loadAgents = async () => {
    setLoading(true)
    setError(null)
    try {
      const data = await listAgents()
      setAgents(data)
    } catch (err) {
      setError('Erro ao carregar agentes')
      console.error(err)
    } finally {
      setLoading(false)
    }
  }

  const handleRemoveAgent = async (agentId: string) => {
    if (!currentUser?.id) return
    if (!confirm('Tem certeza que deseja remover este agente?')) return

    try {
      const result = await apiRemoveAgent(currentUser.id, agentId)
      if (result.success) {
        setAgents(agents.filter(a => a.id !== agentId))
        setSelectedAgent(null)
        setSuccess('Agente removido com sucesso')
        setTimeout(() => setSuccess(null), 3000)
      } else {
        setError(result.error || 'Erro ao remover agente')
      }
    } catch (err) {
      setError('Erro ao remover agente')
      console.error(err)
    }
  }

  const getStatusColor = (status: string) => {
    const colors: Record<string, string> = {
      active: 'bg-success/10 text-success border-success/20',
      inactive: 'bg-ink-200/50 text-ink-500 border-ink-200',
      training: 'bg-warning/10 text-warning border-warning/20',
    }
    return `badge ${colors[status] || colors.inactive}`
  }

  const getRoleBadge = (role: string) => {
    const badges: Record<string, string> = {
      'agent-lead': 'badge-owner',
      'agent-specialist': 'badge-admin',
      'agent-worker': 'badge-member',
      'agent-intern': 'badge-guest',
    }
    return badges[role] || 'badge-guest'
  }

  // Loading state
  if (loading) {
    return (
      <div className="flex items-center justify-center min-h-[400px]">
        <div className="text-center">
          <Loader2 className="w-8 h-8 animate-spin text-accent mx-auto mb-4" />
          <p className="text-ink-500">Carregando agentes...</p>
        </div>
      </div>
    )
  }

  return (
    <div className="space-y-6">
      {/* Notifications */}
      {error && (
        <div className="flex items-center gap-2 p-4 bg-accent/10 text-accent rounded-lg">
          <AlertCircle className="w-5 h-5" />
          {error}
          <button onClick={() => setError(null)} className="ml-auto">✕</button>
        </div>
      )}
      {success && (
        <div className="flex items-center gap-2 p-4 bg-success/10 text-success rounded-lg">
          <CheckCircle className="w-5 h-5" />
          {success}
          <button onClick={() => setSuccess(null)} className="ml-auto">✕</button>
        </div>
      )}

      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Agentes AI</h1>
          <p className="text-ink-500 mt-1">Gerencie os agentes do seu time</p>
        </div>
        <div className="flex items-center gap-2">
          <button 
            className="btn-ghost flex items-center gap-2"
            onClick={loadAgents}
          >
            <RefreshCw className="w-4 h-4" />
          </button>
          {isAdmin && (
            <button 
              className="btn-primary flex items-center gap-2"
              onClick={() => setShowCreator(true)}
            >
              <Plus className="w-4 h-4" />
              Criar Agente
            </button>
          )}
        </div>
      </div>

      {/* Stats */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="stat-card">
          <p className="stat-value">{agents.length}</p>
          <p className="stat-label">Total de Agentes</p>
        </div>
        <div className="stat-card">
          <p className="stat-value text-success">{agents.filter(a => a.status === 'active').length}</p>
          <p className="stat-label">Ativos</p>
        </div>
        <div className="stat-card">
          <p className="stat-value text-warning">{agents.filter(a => a.status === 'training').length}</p>
          <p className="stat-label">Em Treinamento</p>
        </div>
        <div className="stat-card">
          <p className="stat-value text-ink-500">{agents.filter(a => a.status === 'inactive').length}</p>
          <p className="stat-label">Inativos</p>
        </div>
      </div>

      {/* Agents Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
        {agents.map((agent) => (
          <div
            key={agent.id}
            className="card p-5 cursor-pointer hover:shadow-md transition-all"
            onClick={() => setSelectedAgent(agent)}
          >
            <div className="flex items-start justify-between mb-3">
              <div className="flex items-center gap-3">
                <div className="w-12 h-12 rounded-xl bg-accent/10 flex items-center justify-center">
                  <Bot className="w-6 h-6 text-accent" />
                </div>
                <div>
                  <h3 className="font-medium text-ink-900">{agent.name}</h3>
                  <p className="text-xs text-ink-500">{agent.id}</p>
                </div>
              </div>
              <span className={getStatusColor(agent.status)}>{agent.status}</span>
            </div>

            <p className="text-sm text-ink-600 mb-3 line-clamp-2">{agent.soul}</p>

            <div className="flex items-center justify-between pt-3 border-t border-cream-200">
              <span className={getRoleBadge(agent.role)}>{agent.role}</span>
              <div className="flex items-center gap-1">
                {agent.capabilities.slice(0, 3).map((cap) => (
                  <span key={cap} className="text-xs bg-ink-100 text-ink-600 px-2 py-0.5 rounded">
                    {cap}
                  </span>
                ))}
              </div>
            </div>
          </div>
        ))}
      </div>

      {/* Agent Creator Modal */}
      {showCreator && (
        <AgentCreator 
          onClose={() => setShowCreator(false)} 
          onSave={async (agent) => {
            setAgents([...agents, agent])
            setShowCreator(false)
            setSuccess(`Agente "${agent.name}" criado com sucesso!`)
            setTimeout(() => setSuccess(null), 3000)
          }}
          requesterId={currentUser?.id || ''}
        />
      )}

      {/* Agent Detail Modal */}
      {selectedAgent && (
        <div className="fixed inset-0 bg-ink-900/50 flex items-center justify-center z-50" onClick={() => setSelectedAgent(null)}>
          <div className="card p-6 w-full max-w-2xl m-4 max-h-[90vh] overflow-auto" onClick={(e) => e.stopPropagation()}>
            <div className="flex items-start justify-between mb-6">
              <div className="flex items-center gap-4">
                <div className="w-16 h-16 rounded-xl bg-accent/10 flex items-center justify-center">
                  <Bot className="w-8 h-8 text-accent" />
                </div>
                <div>
                  <h2 className="text-xl font-serif font-semibold text-ink-900">{selectedAgent.name}</h2>
                  <p className="text-sm text-ink-500">{selectedAgent.id}</p>
                </div>
              </div>
              <div className="flex items-center gap-2">
                {selectedAgent.status === 'active' ? (
                  <button className="btn-ghost text-warning flex items-center gap-1">
                    <Pause className="w-4 h-4" /> Pausar
                  </button>
                ) : (
                  <button className="btn-ghost text-success flex items-center gap-1">
                    <Play className="w-4 h-4" /> Ativar
                  </button>
                )}
                {isOwner && (
                  <button 
                    className="btn-ghost text-accent flex items-center gap-1"
                    onClick={() => handleRemoveAgent(selectedAgent.id)}
                  >
                    <Trash2 className="w-4 h-4" />
                  </button>
                )}
              </div>
            </div>

            <div className="grid grid-cols-2 gap-6">
              <div>
                <h4 className="text-sm font-medium text-ink-700 mb-2">SOUL.md</h4>
                <div className="p-3 bg-cream-50 rounded-lg text-sm text-ink-600">
                  {selectedAgent.soul}
                </div>
              </div>
              <div>
                <h4 className="text-sm font-medium text-ink-700 mb-2">Workspace</h4>
                <div className="p-3 bg-cream-50 rounded-lg text-sm font-mono text-ink-600">
                  {selectedAgent.workspace}
                </div>
              </div>
            </div>

            <div className="mt-6">
              <h4 className="text-sm font-medium text-ink-700 mb-2">Capacidades</h4>
              <div className="flex flex-wrap gap-2">
                {selectedAgent.capabilities.map((cap) => (
                  <span key={cap} className="text-xs bg-accent/10 text-accent px-2 py-1 rounded">
                    {cap}
                  </span>
                ))}
              </div>
            </div>

            <div className="mt-6 pt-4 border-t border-cream-200 flex justify-end gap-2">
              {isAdmin && (
                <button className="btn-secondary flex items-center gap-2">
                  <Edit className="w-4 h-4" />
                  Editar Agente
                </button>
              )}
              <button className="btn-primary" onClick={() => setSelectedAgent(null)}>
                Fechar
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}

// ============================================
// AGENT CREATOR COMPONENT
// ============================================

interface AgentCreatorProps {
  onClose: () => void
  onSave: (agent: Agent) => void
  requesterId: string
}

function AgentCreator({ onClose, onSave, requesterId }: AgentCreatorProps) {
  const [step, setStep] = useState(1)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [formData, setFormData] = useState({
    name: '',
    role: 'agent-specialist',
    tone: 'professional',
    greeting: 'Olá! Como posso ajudar?',
    personality: '',
    expertise: [] as string[],
    restrictions: [] as string[],
    workspaces: [] as string[],
    tools: [] as string[],
    sharedWith: [] as string[],
    maxTokens: 4096,
    temperature: 0.7,
    proactivity: 'medium',
    verbosity: 'normal',
  })

  const expertiseOptions = [
    { id: 'research', label: 'Pesquisa', icon: '🔍' },
    { id: 'writing', label: 'Escrita', icon: '✍️' },
    { id: 'code', label: 'Código', icon: '💻' },
    { id: 'testing', label: 'Testes/QA', icon: '🧪' },
    { id: 'design', label: 'Design', icon: '🎨' },
    { id: 'analysis', label: 'Análise', icon: '📊' },
    { id: 'coordination', label: 'Coordenação', icon: '🎯' },
    { id: 'moderation', label: 'Moderação', icon: '🛡️' },
  ]

  const toolOptions = [
    { id: 'exec', label: 'Executar Comandos', risk: 'critical' },
    { id: 'read', label: 'Ler Arquivos', risk: 'medium' },
    { id: 'write', label: 'Escrever Arquivos', risk: 'high' },
    { id: 'browser', label: 'Navegador Web', risk: 'medium' },
    { id: 'web_fetch', label: 'Buscar URLs', risk: 'low' },
    { id: 'message', label: 'Enviar Mensagens', risk: 'medium' },
    { id: 'sessions_spawn', label: 'Criar Sub-agentes', risk: 'high' },
  ]

  const toggleExpertise = (id: string) => {
    setFormData(prev => ({
      ...prev,
      expertise: prev.expertise.includes(id)
        ? prev.expertise.filter(e => e !== id)
        : [...prev.expertise, id]
    }))
  }

  const toggleTool = (id: string) => {
    setFormData(prev => ({
      ...prev,
      tools: prev.tools.includes(id)
        ? prev.tools.filter(t => t !== id)
        : [...prev.tools, id]
    }))
  }

  const generateAgentId = () => {
    return `agent_${formData.name.toLowerCase().replace(/\s+/g, '_')}_${Date.now().toString(36)}`
  }

  const generateSoul = () => {
    const expertiseStr = formData.expertise.map(e => 
      expertiseOptions.find(opt => opt.id === e)?.label
    ).join(', ')

    return `${formData.personality || 'Agente especializado.'} Especialidades: ${expertseStr || 'Geral'}. Tom: ${formData.tone}. ${formData.restrictions.length > 0 ? `Restrições: ${formData.restrictions.join(', ')}.` : ''}`
  }

  const handleCreate = async () => {
    setLoading(true)
    setError(null)
    
    try {
      const params: CreateAgentParams = {
        name: formData.name,
        role: formData.role,
        tone: formData.tone,
        greeting: formData.greeting,
        personality: formData.personality,
        expertise: formData.expertise,
        restrictions: formData.restrictions,
        tools: formData.tools,
        sharedWith: formData.sharedWith,
        maxTokens: formData.maxTokens,
        temperature: formData.temperature,
        proactivity: formData.proactivity,
        verbosity: formData.verbosity,
      }

      const result = await apiCreateAgent(requesterId, params)
      
      if (result.success && result.agent) {
        // Behavior automaticamente adicionado ao agent_behavior.json
        // Workspace automaticamente criado
        onSave(result.agent)
      } else {
        setError(result.error || 'Erro ao criar agente')
      }
    } catch (err) {
      setError('Erro ao criar agente')
      console.error(err)
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="fixed inset-0 bg-ink-900/50 flex items-center justify-center z-50" onClick={onClose}>
      <div className="card w-full max-w-4xl m-4 max-h-[90vh] overflow-hidden flex flex-col" onClick={(e) => e.stopPropagation()}>
        {/* Error notification */}
        {error && (
          <div className="m-4 p-3 bg-accent/10 text-accent rounded-lg flex items-center gap-2">
            <AlertCircle className="w-4 h-4" />
            {error}
          </div>
        )}
        
        {/* Header */}
        <div className="p-6 border-b border-cream-200">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 rounded-lg bg-accent/10 flex items-center justify-center">
                <Brain className="w-5 h-5 text-accent" />
              </div>
              <div>
                <h2 className="text-xl font-serif font-semibold text-ink-900">Criar Novo Agente</h2>
                <p className="text-sm text-ink-500">Configure personalidade, habilidades e permissões</p>
              </div>
            </div>
            <button className="btn-ghost" onClick={onClose}>✕</button>
          </div>

          {/* Progress */}
          <div className="flex items-center gap-2 mt-6">
            {[1, 2, 3, 4].map((s) => (
              <div key={s} className="flex items-center flex-1">
                <div className={`w-8 h-8 rounded-full flex items-center justify-center text-sm font-medium ${
                  step >= s ? 'bg-accent text-white' : 'bg-cream-200 text-ink-500'
                }`}>
                  {s}
                </div>
                {s < 4 && <div className={`flex-1 h-1 mx-2 ${step > s ? 'bg-accent' : 'bg-cream-200'}`} />}
              </div>
            ))}
          </div>
        </div>

        {/* Content */}
        <div className="flex-1 overflow-auto p-6">
          {/* Step 1: Identity */}
          {step === 1 && (
            <div className="space-y-6">
              <div>
                <h3 className="text-lg font-medium text-ink-900 mb-4">Identidade do Agente</h3>
                
                <div className="grid grid-cols-2 gap-4">
                  <div>
                    <label className="label">Nome do Agente</label>
                    <input
                      type="text"
                      className="input"
                      placeholder="Ex: Jarvis, Shuri, Loki..."
                      value={formData.name}
                      onChange={(e) => setFormData({ ...formData, name: e.target.value })}
                    />
                  </div>
                  <div>
                    <label className="label">Tipo de Cargo</label>
                    <select
                      className="input"
                      value={formData.role}
                      onChange={(e) => setFormData({ ...formData, role: e.target.value })}
                    >
                      <option value="agent-lead">Lead (Coordenador)</option>
                      <option value="agent-specialist">Specialist (Especialista)</option>
                      <option value="agent-worker">Worker (Executor)</option>
                      <option value="agent-intern">Intern (Em treinamento)</option>
                    </select>
                  </div>
                </div>

                <div className="mt-4">
                  <label className="label">Tom de Conversa</label>
                  <div className="grid grid-cols-4 gap-2">
                    {['professional', 'friendly', 'technical', 'casual'].map((tone) => (
                      <button
                        key={tone}
                        className={`p-3 rounded-lg border text-sm capitalize ${
                          formData.tone === tone
                            ? 'border-accent bg-accent/10 text-accent'
                            : 'border-cream-300 hover:border-ink-300'
                        }`}
                        onClick={() => setFormData({ ...formData, tone })}
                      >
                        {tone === 'professional' && '💼 '}
                        {tone === 'friendly' && '😊 '}
                        {tone === 'technical' && '🔧 '}
                        {tone === 'casual' && '☕ '}
                        {tone}
                      </button>
                    ))}
                  </div>
                </div>

                <div className="mt-4">
                  <label className="label">Saudação Padrão</label>
                  <input
                    type="text"
                    className="input"
                    placeholder="Olá! Como posso ajudar?"
                    value={formData.greeting}
                    onChange={(e) => setFormData({ ...formData, greeting: e.target.value })}
                  />
                </div>

                <div className="mt-4">
                  <label className="label">Descrição da Personalidade</label>
                  <textarea
                    className="input min-h-[100px]"
                    placeholder="Descreva a personalidade e comportamento do agente..."
                    value={formData.personality}
                    onChange={(e) => setFormData({ ...formData, personality: e.target.value })}
                  />
                </div>
              </div>
            </div>
          )}

          {/* Step 2: Expertise */}
          {step === 2 && (
            <div className="space-y-6">
              <div>
                <h3 className="text-lg font-medium text-ink-900 mb-4">Áreas de Especialização</h3>
                <p className="text-sm text-ink-500 mb-4">Selecione as especialidades do agente</p>
                
                <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
                  {expertiseOptions.map((exp) => (
                    <button
                      key={exp.id}
                      className={`p-4 rounded-xl border text-left transition-all ${
                        formData.expertise.includes(exp.id)
                          ? 'border-accent bg-accent/5'
                          : 'border-cream-300 hover:border-ink-300'
                      }`}
                      onClick={() => toggleExpertise(exp.id)}
                    >
                      <span className="text-2xl">{exp.icon}</span>
                      <p className="font-medium text-ink-800 mt-2">{exp.label}</p>
                    </button>
                  ))}
                </div>

                <div className="mt-6">
                  <label className="label">Restrições (opcional)</label>
                  <textarea
                    className="input min-h-[80px]"
                    placeholder="Ex: Não acessar dados de produção, não enviar mensagens para externo..."
                    value={formData.restrictions.join('\n')}
                    onChange={(e) => setFormData({ ...formData, restrictions: e.target.value.split('\n').filter(Boolean) })}
                  />
                </div>
              </div>
            </div>
          )}

          {/* Step 3: Tools & Permissions */}
          {step === 3 && (
            <div className="space-y-6">
              <div>
                <h3 className="text-lg font-medium text-ink-900 mb-4">Tools e Permissões</h3>
                <p className="text-sm text-ink-500 mb-4">Defina quais ferramentas o agente pode usar</p>
                
                <div className="space-y-3">
                  {toolOptions.map((tool) => (
                    <div
                      key={tool.id}
                      className={`flex items-center justify-between p-4 rounded-lg border ${
                        formData.tools.includes(tool.id)
                          ? 'border-accent bg-accent/5'
                          : 'border-cream-300'
                      }`}
                    >
                      <div className="flex items-center gap-3">
                        <input
                          type="checkbox"
                          checked={formData.tools.includes(tool.id)}
                          onChange={() => toggleTool(tool.id)}
                          className="w-4 h-4 accent-accent"
                        />
                        <div>
                          <p className="font-medium text-ink-800">{tool.label}</p>
                          <p className="text-xs text-ink-500">Tool: {tool.id}</p>
                        </div>
                      </div>
                      <span className={`text-xs px-2 py-1 rounded ${
                        tool.risk === 'critical' ? 'bg-accent/10 text-accent' :
                        tool.risk === 'high' ? 'bg-warning/10 text-warning' :
                        tool.risk === 'medium' ? 'bg-ink-100 text-ink-600' :
                        'bg-success/10 text-success'
                      }`}>
                        {tool.risk}
                      </span>
                    </div>
                  ))}
                </div>

                <div className="mt-6 grid grid-cols-2 gap-4">
                  <div>
                    <label className="label">Max Tokens</label>
                    <input
                      type="number"
                      className="input"
                      value={formData.maxTokens}
                      onChange={(e) => setFormData({ ...formData, maxTokens: parseInt(e.target.value) })}
                    />
                  </div>
                  <div>
                    <label className="label">Temperatura (0.0 - 1.0)</label>
                    <input
                      type="range"
                      min="0"
                      max="1"
                      step="0.1"
                      value={formData.temperature}
                      onChange={(e) => setFormData({ ...formData, temperature: parseFloat(e.target.value) })}
                      className="w-full"
                    />
                    <div className="flex justify-between text-xs text-ink-500">
                      <span>Preciso</span>
                      <span>{formData.temperature}</span>
                      <span>Criativo</span>
                    </div>
                  </div>
                </div>

                <div className="mt-4 grid grid-cols-2 gap-4">
                  <div>
                    <label className="label">Proatividade</label>
                    <select
                      className="input"
                      value={formData.proactivity}
                      onChange={(e) => setFormData({ ...formData, proactivity: e.target.value })}
                    >
                      <option value="none">Nenhuma</option>
                      <option value="low">Baixa</option>
                      <option value="medium">Média</option>
                      <option value="high">Alta</option>
                    </select>
                  </div>
                  <div>
                    <label className="label">Verbosidade</label>
                    <select
                      className="input"
                      value={formData.verbosity}
                      onChange={(e) => setFormData({ ...formData, verbosity: e.target.value })}
                    >
                      <option value="minimal">Mínima</option>
                      <option value="short">Curta</option>
                      <option value="normal">Normal</option>
                      <option value="detailed">Detalhada</option>
                    </select>
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* Step 4: Workspace & Sharing */}
          {step === 4 && (
            <div className="space-y-6">
              <div>
                <h3 className="text-lg font-medium text-ink-900 mb-4">Workspace e Compartilhamento</h3>
                
                <div className="p-4 bg-cream-50 rounded-lg mb-4">
                  <p className="text-sm text-ink-600">
                    <strong>Workspace:</strong> /workspace/agents/{formData.name.toLowerCase().replace(/\s+/g, '_') || 'novo_agente'}
                  </p>
                  <p className="text-xs text-ink-500 mt-1">
                    O agente terá acesso completo ao seu workspace individual.
                  </p>
                </div>

                <div>
                  <label className="label">Compartilhar com outros Agents</label>
                  <p className="text-xs text-ink-500 mb-2">Selecione outros agents que podem acessar o workspace deste agente</p>
                  <div className="grid grid-cols-2 gap-2">
                    {['jarvis', 'shuri', 'loki', 'friday', 'wanda'].map((agent) => (
                      <label key={agent} className="flex items-center gap-2 p-2 rounded hover:bg-cream-100">
                        <input
                          type="checkbox"
                          checked={formData.sharedWith.includes(agent)}
                          onChange={(e) => {
                            if (e.target.checked) {
                              setFormData({ ...formData, sharedWith: [...formData.sharedWith, agent] })
                            } else {
                              setFormData({ ...formData, sharedWith: formData.sharedWith.filter(a => a !== agent) })
                            }
                          }}
                          className="w-4 h-4 accent-accent"
                        />
                        <span className="text-sm text-ink-700 capitalize">{agent}</span>
                      </label>
                    ))}
                  </div>
                </div>

                {/* Preview */}
                <div className="mt-6 p-4 border border-cream-300 rounded-lg">
                  <h4 className="text-sm font-medium text-ink-700 mb-3">Preview do SOUL.md</h4>
                  <pre className="text-xs text-ink-600 whitespace-pre-wrap font-mono bg-ink-50 p-3 rounded">
{`# SOUL.md — ${formData.name || 'Novo Agente'}

## Personalidade
${formData.personality || 'Agente especializado do time.'}

## Tom
${formData.tone}

## Saudação
"${formData.greeting}"

## Especialidades
${formData.expertise.map(e => `- ${expertiseOptions.find(opt => opt.id === e)?.label || e}`).join('\n') || '- Geral'}

## Restrições
${formData.restrictions.map(r => `- ${r}`).join('\n') || '- Nenhuma específica'}

## Configuração
- Proatividade: ${formData.proactivity}
- Verbosidade: ${formData.verbosity}
- Temperatura: ${formData.temperature}
- Max Tokens: ${formData.maxTokens}
`}
                  </pre>
                </div>
              </div>
            </div>
          )}
        </div>

        {/* Footer */}
        <div className="p-6 border-t border-cream-200 flex justify-between">
          <button
            className="btn-ghost"
            onClick={() => step > 1 ? setStep(step - 1) : onClose()}
            disabled={loading}
          >
            {step > 1 ? '← Anterior' : 'Cancelar'}
          </button>
          
          {step < 4 ? (
            <button
              className="btn-primary"
              onClick={() => setStep(step + 1)}
              disabled={step === 1 && !formData.name}
            >
              Próximo →
            </button>
          ) : (
            <button
              className="btn-primary flex items-center gap-2"
              onClick={handleCreate}
              disabled={!formData.name || loading}
            >
              {loading ? (
                <>
                  <Loader2 className="w-4 h-4 animate-spin" />
                  Criando...
                </>
              ) : (
                <>
                  <Bot className="w-4 h-4" />
                  Criar Agente
                </>
              )}
            </button>
          )}
        </div>
      </div>
    </div>
  )
}
