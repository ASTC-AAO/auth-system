// API helper para Auth System
// Integra o React UI com os scripts bash do backend

const API_BASE = '/api/auth-system'

// Simula chamadas ao backend - em produção, seria um servidor Express/Fastify
// que executaria os scripts bash

export interface Agent {
  id: string
  name: string
  role: string
  level: number
  status: 'active' | 'inactive' | 'training'
  workspace: string
  soul: string
  capabilities: string[]
  createdAt: string
}

export interface AgentBehavior {
  tone: string
  prompt: string
  style: {
    greeting: string
    formality: string
    verbosity: string
    proactivity: string
  }
}

export interface CreateAgentParams {
  name: string
  role: string
  tone: string
  greeting: string
  personality: string
  expertise: string[]
  restrictions: string[]
  tools: string[]
  sharedWith: string[]
  maxTokens: number
  temperature: number
  proactivity: string
  verbosity: string
}

// Gera ID único para o agent
function generateAgentId(name: string): string {
  const sanitized = name.toLowerCase().replace(/[^a-z0-9]/g, '_')
  const timestamp = Date.now().toString(36)
  return `agent_${sanitized}_${timestamp}`
}

// Gera behavior JSON para o agent
function generateBehavior(params: CreateAgentParams): AgentBehavior {
  const toneMap: Record<string, string> = {
    professional: 'professional_collaborative',
    friendly: 'friendly_helpful',
    technical: 'expert',
    casual: 'executor',
  }

  const verbosityMap: Record<string, string> = {
    minimal: 'conciso',
    short: 'curto',
    normal: 'normal',
    detailed: 'detalhado',
  }

  const proactivityMap: Record<string, string> = {
    none: 'nenhum',
    low: 'baixo',
    medium: 'médio',
    high: 'alto',
  }

  const expertiseStr = params.expertise.join(', ')
  const restrictionsStr = params.restrictions.length > 0 
    ? ` Restrições: ${params.restrictions.join(', ')}.` 
    : ''

  return {
    tone: toneMap[params.tone] || params.tone,
    prompt: `${params.personality || 'Agente especializado.'} Especialidades: ${expertiseStr || 'Geral'}.${restrictionsStr} Tom: ${params.tone}.`,
    style: {
      greeting: params.greeting,
      formality: params.tone === 'professional' ? 'média' : 'baixa',
      verbosity: verbosityMap[params.verbosity] || params.verbosity,
      proactivity: proactivityMap[params.proactivity] || params.proactivity,
    }
  }
}

// Simula delay de rede
const delay = (ms: number) => new Promise(resolve => setTimeout(resolve, ms))

// API Functions

export async function listAgents(): Promise<Agent[]> {
  // Em produção: fetch(`${API_BASE}/agents`)
  // Por enquanto, retorna dados mockados
  await delay(300)
  
  return [
    {
      id: 'agent_jarvis',
      name: 'Jarvis',
      role: 'agent-lead',
      level: 60,
      status: 'active',
      workspace: '/workspace/agents/jarvis',
      soul: 'Coordenador do time. Delega tarefas, monitora progresso.',
      capabilities: ['coordination', 'delegation', 'monitoring', 'spawn_agents'],
      createdAt: '2024-01-01T00:00:00Z'
    },
    {
      id: 'agent_shuri',
      name: 'Shuri',
      role: 'agent-specialist',
      level: 40,
      status: 'active',
      workspace: '/workspace/agents/shuri',
      soul: 'Especialista em QA. Testa features, encontra edge cases.',
      capabilities: ['testing', 'qa', 'edge_cases', 'screenshots'],
      createdAt: '2024-01-15T00:00:00Z'
    },
    {
      id: 'agent_loki',
      name: 'Loki',
      role: 'agent-specialist',
      level: 40,
      status: 'active',
      workspace: '/workspace/agents/loki',
      soul: 'Escritor de conteúdo. Pro-Oxford comma, anti-passive voice.',
      capabilities: ['writing', 'content', 'editing'],
      createdAt: '2024-02-01T00:00:00Z'
    },
    {
      id: 'agent_friday',
      name: 'Friday',
      role: 'agent-worker',
      level: 20,
      status: 'active',
      workspace: '/workspace/agents/friday',
      soul: 'Executor de tarefas. Código limpo e testado.',
      capabilities: ['code', 'execute', 'implement'],
      createdAt: '2024-02-15T00:00:00Z'
    }
  ]
}

export async function createAgent(
  requesterId: string,
  params: CreateAgentParams
): Promise<{ success: boolean; agent?: Agent; error?: string }> {
  // Em produção: POST `${API_BASE}/agents`
  await delay(500)

  const agentId = generateAgentId(params.name)
  const behavior = generateBehavior(params)
  
  // Em produção, isso chamaria:
  // ./scripts/gatekeeper.sh create-agent "$requesterId" "$agentId" "$params.name" "$params.role" '$(jq -n ...)'
  
  const roleLevelMap: Record<string, number> = {
    'agent-lead': 60,
    'agent-specialist': 40,
    'agent-worker': 20,
    'agent-intern': 10,
  }

  const agent: Agent = {
    id: agentId,
    name: params.name,
    role: params.role,
    level: roleLevelMap[params.role] || 20,
    status: 'training',
    workspace: `/workspace/agents/${params.name.toLowerCase().replace(/\s+/g, '_')}`,
    soul: behavior.prompt,
    capabilities: params.expertise,
    createdAt: new Date().toISOString()
  }

  console.log('Creating agent with behavior:', {
    agentId,
    name: params.name,
    role: params.role,
    behavior
  })

  return { success: true, agent }
}

export async function removeAgent(
  requesterId: string,
  agentId: string
): Promise<{ success: boolean; error?: string }> {
  // Em produção: DELETE `${API_BASE}/agents/${agentId}`
  await delay(300)

  // Em produção, isso chamaria:
  // ./scripts/gatekeeper.sh remove-agent "$requesterId" "$agentId"

  console.log('Removing agent:', agentId)
  return { success: true }
}

export async function updateAgentBehavior(
  requesterId: string,
  agentId: string,
  behavior: AgentBehavior
): Promise<{ success: boolean; error?: string }> {
  // Em produção: PATCH `${API_BASE}/agents/${agentId}/behavior`
  await delay(300)

  console.log('Updating behavior for agent:', agentId, behavior)
  return { success: true }
}

export async function getAgentBehavior(agentId: string): Promise<AgentBehavior | null> {
  // Em produção: GET `${API_BASE}/agents/${agentId}/behavior`
  await delay(200)

  // Retorna behavior padrão para o cargo do agent
  return {
    tone: 'professional_collaborative',
    prompt: 'Agente especializado do time.',
    style: {
      greeting: 'Olá! Como posso ajudar?',
      formality: 'média',
      verbosity: 'normal',
      proactivity: 'médio',
    }
  }
}

// Workspace API

export async function checkWorkspaceAccess(
  userId: string,
  path: string,
  accessType: 'read' | 'write' | 'exec'
): Promise<{ allowed: boolean; error?: string }> {
  // Em produção: GET `${API_BASE}/workspace/check?user=${userId}&path=${path}&access=${accessType}`
  await delay(100)

  console.log('Checking workspace access:', { userId, path, accessType })
  return { allowed: true }
}

// Tool Permission API

export async function checkToolPermission(
  userId: string,
  toolName: string,
  context?: string
): Promise<{ allowed: boolean; error?: string }> {
  // Em produção: GET `${API_BASE}/tools/check?user=${userId}&tool=${toolName}`
  await delay(100)

  console.log('Checking tool permission:', { userId, toolName, context })
  return { allowed: true }
}

// Behavior Prompt API

export async function getBehaviorPrompt(userId: string): Promise<string> {
  // Em produção: GET `${API_BASE}/behavior/${userId}`
  await delay(100)

  return 'Você é um assistente prestativo do sistema OpenClaw.'
}
