import { useState } from 'react'
import { Folder, FolderOpen, Lock, Unlock, Share2, Plus, Eye, Edit, Trash2, Users, Bot } from 'lucide-react'
import { useAuthStore } from '../hooks/useAuth'

interface WorkspaceItem {
  path: string
  type: 'folder' | 'file'
  access: {
    read: string[]
    write: string[]
    exec: string[]
  }
  shared: boolean
  owner?: string
}

interface SharingRule {
  id: string
  name: string
  agents: string[]
  paths: string[]
  access: 'read-write' | 'read-only'
  purpose: string
}

const mockWorkspaces: WorkspaceItem[] = [
  { path: '/workspace', type: 'folder', access: { read: ['owner'], write: ['owner'], exec: ['owner'] }, shared: false },
  { path: '/workspace/shared', type: 'folder', access: { read: ['owner'], write: ['owner'], exec: ['owner'] }, shared: false, owner: 'owner' },
  { path: '/workspace/team', type: 'folder', access: { read: ['owner', 'admin', 'agent-lead', 'agent-specialist'], write: ['owner', 'admin', 'agent-lead', 'agent-specialist'], exec: [] }, shared: true },
  { path: '/workspace/public', type: 'folder', access: { read: ['owner', 'admin', 'member'], write: ['owner', 'admin'], exec: [] }, shared: true },
  { path: '/workspace/agents', type: 'folder', access: { read: ['owner', 'admin'], write: [], exec: [] }, shared: false },
  { path: '/workspace/agents/jarvis', type: 'folder', access: { read: ['owner', 'jarvis'], write: ['owner', 'jarvis'], exec: ['owner', 'jarvis'] }, shared: false, owner: 'jarvis' },
  { path: '/workspace/agents/jarvis/SOUL.md', type: 'file', access: { read: ['owner', 'jarvis'], write: ['owner', 'jarvis'], exec: [] }, shared: false, owner: 'jarvis' },
  { path: '/workspace/agents/jarvis/memory', type: 'folder', access: { read: ['owner', 'jarvis'], write: ['owner', 'jarvis'], exec: [] }, shared: false, owner: 'jarvis' },
  { path: '/workspace/agents/shuri', type: 'folder', access: { read: ['owner', 'shuri'], write: ['owner', 'shuri'], exec: ['owner', 'shuri'] }, shared: false, owner: 'shuri' },
  { path: '/workspace/agents/loki', type: 'folder', access: { read: ['owner', 'loki'], write: ['owner', 'loki'], exec: ['owner', 'loki'] }, shared: false, owner: 'loki' },
  { path: '/workspace/agents/loki/drafts', type: 'folder', access: { read: ['owner', 'loki', 'wanda'], write: ['owner', 'loki', 'wanda'], exec: [] }, shared: true, owner: 'loki' },
  { path: '/workspace/agents/wanda', type: 'folder', access: { read: ['owner', 'wanda'], write: ['owner', 'wanda'], exec: ['owner', 'wanda'] }, shared: false, owner: 'wanda' },
  { path: '/workspace/agents/wanda/drafts', type: 'folder', access: { read: ['owner', 'wanda', 'loki'], write: ['owner', 'wanda', 'loki'], exec: [] }, shared: true, owner: 'wanda' },
]

const mockSharingRules: SharingRule[] = [
  { id: '1', name: 'loki-wanda-content', agents: ['loki', 'wanda'], paths: ['/workspace/agents/loki/drafts', '/workspace/agents/wanda/drafts'], access: 'read-write', purpose: 'Colaboração em conteúdo visual/texto' },
  { id: '2', name: 'jarvis-all-outputs', agents: ['jarvis'], paths: ['/workspace/agents/*/output', '/workspace/agents/*/memory/WORKING.md'], access: 'read-only', purpose: 'Coordenação e monitoramento' },
  { id: '3', name: 'research-team', agents: ['shuri', 'fury'], paths: ['/workspace/team/research'], access: 'read-write', purpose: 'Compartilhamento de pesquisas' },
]

export default function Workspaces() {
  const { currentUser } = useAuthStore()
  const [selectedPath, setSelectedPath] = useState<WorkspaceItem | null>(null)
  const [showSharingModal, setShowSharingModal] = useState(false)
  const [sharingRules, setSharingRules] = useState<SharingRule[]>(mockSharingRules)
  const [expandedPaths, setExpandedPaths] = useState<string[]>(['/workspace', '/workspace/agents'])

  const isOwner = currentUser?.role === 'owner'
  const isAdmin = currentUser?.role === 'admin' || isOwner

  const getAccessBadge = (roles: string[], type: 'read' | 'write' | 'exec') => {
    const colors: Record<string, string> = {
      read: 'bg-success/10 text-success',
      write: 'bg-warning/10 text-warning',
      exec: 'bg-accent/10 text-accent',
    }
    return (
      <span className={`text-xs px-2 py-0.5 rounded ${colors[type]}`}>
        {roles.length} {type === 'read' ? 'R' : type === 'write' ? 'W' : 'X'}
      </span>
    )
  }

  const isExpanded = (path: string) => expandedPaths.includes(path)
  
  const toggleExpand = (path: string) => {
    setExpandedPaths(prev => 
      prev.includes(path) ? prev.filter(p => p !== path) : [...prev, path]
    )
  }

  const getChildren = (parentPath: string) => {
    return mockWorkspaces.filter(w => {
      const parent = w.path.substring(0, w.path.lastIndexOf('/'))
      return parent === parentPath
    })
  }

  const renderTree = (items: WorkspaceItem[], parentPath: string = '') => {
    const children = items.filter(item => {
      if (parentPath === '') {
        return !item.path.includes('/', 1)
      }
      const parent = item.path.substring(0, item.path.lastIndexOf('/'))
      return parent === parentPath
    })

    return children.map((item) => {
      const hasChildren = mockWorkspaces.some(w => w.path.startsWith(item.path + '/'))
      const indent = (item.path.match(/\//g) || []).length - 1

      return (
        <div key={item.path}>
          <div
            className={`flex items-center gap-2 p-2 rounded-lg hover:bg-cream-100 cursor-pointer ${
              selectedPath?.path === item.path ? 'bg-accent/5 border-l-2 border-accent' : ''
            }`}
            style={{ paddingLeft: `${indent * 16 + 8}px` }}
            onClick={() => setSelectedPath(item)}
          >
            {hasChildren ? (
              <button onClick={(e) => { e.stopPropagation(); toggleExpand(item.path) }}>
                {isExpanded(item.path) ? (
                  <FolderOpen className="w-4 h-4 text-accent" />
                ) : (
                  <Folder className="w-4 h-4 text-ink-400" />
                )}
              </button>
            ) : item.type === 'folder' ? (
              <Folder className="w-4 h-4 text-ink-400" />
            ) : (
              <span className="w-4 h-4 text-center text-xs text-ink-400">📄</span>
            )}
            
            <span className="flex-1 text-sm text-ink-700 truncate">
              {item.path.split('/').pop()}
            </span>
            
            {item.shared && <Share2 className="w-3 h-3 text-accent" />}
            
            <div className="flex items-center gap-1">
              {getAccessBadge(item.access.read, 'read')}
              {getAccessBadge(item.access.write, 'write')}
            </div>
          </div>
          
          {hasChildren && isExpanded(item.path) && renderTree(items, item.path)}
        </div>
      )
    })
  }

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-serif font-bold text-ink-900">Workspaces</h1>
          <p className="text-ink-500 mt-1">Gerencie acessos e compartilhamento de pastas</p>
        </div>
        <div className="flex items-center gap-2">
          {isAdmin && (
            <button className="btn-secondary flex items-center gap-2" onClick={() => setShowSharingModal(true)}>
              <Share2 className="w-4 h-4" />
              Regras de Compartilhamento
            </button>
          )}
        </div>
      </div>

      {/* Stats */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="stat-card">
          <div className="flex items-center gap-3">
            <Folder className="w-8 h-8 text-accent" />
            <div>
              <p className="stat-value">{mockWorkspaces.filter(w => w.type === 'folder').length}</p>
              <p className="stat-label">Pastas</p>
            </div>
          </div>
        </div>
        <div className="stat-card">
          <div className="flex items-center gap-3">
            <Share2 className="w-8 h-8 text-accent" />
            <div>
              <p className="stat-value">{sharingRules.length}</p>
              <p className="stat-label">Regras de Sharing</p>
            </div>
          </div>
        </div>
        <div className="stat-card">
          <div className="flex items-center gap-3">
            <Unlock className="w-8 h-8 text-success" />
            <div>
              <p className="stat-value">{mockWorkspaces.filter(w => w.shared).length}</p>
              <p className="stat-label">Pastas Compartilhadas</p>
            </div>
          </div>
        </div>
        <div className="stat-card">
          <div className="flex items-center gap-3">
            <Lock className="w-8 h-8 text-ink-400" />
            <div>
              <p className="stat-value">{mockWorkspaces.filter(w => !w.shared).length}</p>
              <p className="stat-label">Pastas Privadas</p>
            </div>
          </div>
        </div>
      </div>

      {/* Main Content */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Tree View */}
        <div className="lg:col-span-2 card p-4">
          <h3 className="font-medium text-ink-800 mb-3 flex items-center gap-2">
            <Folder className="w-4 h-4" />
            Estrutura de Workspaces
          </h3>
          <div className="max-h-[500px] overflow-auto">
            {renderTree(mockWorkspaces)}
          </div>
        </div>

        {/* Details Panel */}
        <div className="card p-4">
          {selectedPath ? (
            <div>
              <h3 className="font-medium text-ink-800 mb-3">Detalhes do Path</h3>
              
              <div className="space-y-4">
                <div className="p-3 bg-cream-50 rounded-lg">
                  <p className="text-xs text-ink-500">Caminho</p>
                  <p className="font-mono text-sm text-ink-800 break-all">{selectedPath.path}</p>
                </div>

                {selectedPath.owner && (
                  <div className="p-3 bg-accent/5 rounded-lg">
                    <p className="text-xs text-ink-500">Owner</p>
                    <p className="font-medium text-accent capitalize">{selectedPath.owner}</p>
                  </div>
                )}

                <div>
                  <h4 className="text-sm font-medium text-ink-700 mb-2">Permissões</h4>
                  
                  <div className="space-y-2">
                    <div className="flex items-center justify-between p-2 bg-cream-50 rounded">
                      <div className="flex items-center gap-2">
                        <Eye className="w-4 h-4 text-success" />
                        <span className="text-sm">Leitura</span>
                      </div>
                      <div className="flex flex-wrap gap-1">
                        {selectedPath.access.read.map(r => (
                          <span key={r} className="text-xs bg-success/10 text-success px-2 py-0.5 rounded capitalize">{r}</span>
                        ))}
                      </div>
                    </div>
                    
                    <div className="flex items-center justify-between p-2 bg-cream-50 rounded">
                      <div className="flex items-center gap-2">
                        <Edit className="w-4 h-4 text-warning" />
                        <span className="text-sm">Escrita</span>
                      </div>
                      <div className="flex flex-wrap gap-1">
                        {selectedPath.access.write.length > 0 ? selectedPath.access.write.map(r => (
                          <span key={r} className="text-xs bg-warning/10 text-warning px-2 py-0.5 rounded capitalize">{r}</span>
                        )) : <span className="text-xs text-ink-400">Nenhum</span>}
                      </div>
                    </div>
                    
                    <div className="flex items-center justify-between p-2 bg-cream-50 rounded">
                      <div className="flex items-center gap-2">
                        <Trash2 className="w-4 h-4 text-accent" />
                        <span className="text-sm">Execução</span>
                      </div>
                      <div className="flex flex-wrap gap-1">
                        {selectedPath.access.exec.length > 0 ? selectedPath.access.exec.map(r => (
                          <span key={r} className="text-xs bg-accent/10 text-accent px-2 py-0.5 rounded capitalize">{r}</span>
                        )) : <span className="text-xs text-ink-400">Nenhum</span>}
                      </div>
                    </div>
                  </div>
                </div>

                {selectedPath.shared && (
                  <div className="p-3 bg-accent/5 rounded-lg">
                    <div className="flex items-center gap-2 text-accent">
                      <Share2 className="w-4 h-4" />
                      <span className="text-sm font-medium">Esta pasta é compartilhada</span>
                    </div>
                  </div>
                )}
              </div>
            </div>
          ) : (
            <div className="text-center py-8 text-ink-500">
              <Folder className="w-12 h-12 mx-auto mb-2 opacity-30" />
              <p>Selecione um path para ver detalhes</p>
            </div>
          )}
        </div>
      </div>

      {/* Sharing Rules Modal */}
      {showSharingModal && (
        <div className="fixed inset-0 bg-ink-900/50 flex items-center justify-center z-50" onClick={() => setShowSharingModal(false)}>
          <div className="card p-6 w-full max-w-2xl m-4" onClick={(e) => e.stopPropagation()}>
            <div className="flex items-center justify-between mb-6">
              <h2 className="text-xl font-serif font-semibold text-ink-900">Regras de Compartilhamento</h2>
              {isOwner && (
                <button className="btn-primary text-sm flex items-center gap-1">
                  <Plus className="w-4 h-4" />
                  Nova Regra
                </button>
              )}
            </div>

            <div className="space-y-3">
              {sharingRules.map((rule) => (
                <div key={rule.id} className="p-4 border border-cream-300 rounded-lg">
                  <div className="flex items-center justify-between mb-2">
                    <h4 className="font-medium text-ink-800">{rule.name}</h4>
                    <span className={`text-xs px-2 py-1 rounded ${
                      rule.access === 'read-write' ? 'bg-success/10 text-success' : 'bg-ink-100 text-ink-600'
                    }`}>
                      {rule.access}
                    </span>
                  </div>
                  
                  <div className="flex items-center gap-4 text-sm text-ink-600">
                    <div className="flex items-center gap-1">
                      <Users className="w-3 h-3" />
                      {rule.agents.join(', ')}
                    </div>
                    <div className="flex items-center gap-1">
                      <Folder className="w-3 h-3" />
                      {rule.paths.length} paths
                    </div>
                  </div>
                  
                  <p className="text-xs text-ink-500 mt-2">{rule.purpose}</p>
                  
                  {isOwner && (
                    <div className="flex gap-2 mt-3 pt-3 border-t border-cream-200">
                      <button className="text-xs text-ink-500 hover:text-accent">Editar</button>
                      <button className="text-xs text-accent hover:text-accent-dark">Remover</button>
                    </div>
                  )}
                </div>
              ))}
            </div>

            <div className="mt-6 flex justify-end">
              <button className="btn-primary" onClick={() => setShowSharingModal(false)}>
                Fechar
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
