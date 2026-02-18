import { create } from 'zustand'
import { persist } from 'zustand/middleware'

export interface User {
  id: string
  name: string
  role: 'owner' | 'admin' | 'moderator' | 'member' | 'guest'
  level: number
  status: 'active' | 'suspended' | 'pending'
  createdAt: string
  email?: string
  identities: Identity[]
}

export interface Identity {
  id: number
  channel: string
  channelUserId: string
  isPrimary: boolean
  verified: boolean
  createdAt: string
}

export interface Role {
  name: string
  level: number
  permissions: string[]
  description: string
  userCount?: number
}

export interface AuditLog {
  id: number
  timestamp: string
  action: string
  actorId: string
  actorRole: string
  targetId: string
  targetType: string
  details: string
  success: boolean
}

interface AuthState {
  isAuthenticated: boolean
  currentUser: User | null
  users: User[]
  roles: Role[]
  auditLogs: AuditLog[]
  
  // Actions
  login: (user: User) => void
  logout: () => void
  setUsers: (users: User[]) => void
  setRoles: (roles: Role[]) => void
  setAuditLogs: (logs: AuditLog[]) => void
  updateUser: (id: string, updates: Partial<User>) => void
  addUser: (user: User) => void
  removeUser: (id: string) => void
}

export const useAuthStore = create<AuthState>()(
  persist(
    (set, get) => ({
      isAuthenticated: false,
      currentUser: null,
      users: [],
      roles: [],
      auditLogs: [],

      login: (user) => set({ isAuthenticated: true, currentUser: user }),
      
      logout: () => set({ isAuthenticated: false, currentUser: null }),

      setUsers: (users) => set({ users }),
      
      setRoles: (roles) => set({ roles }),
      
      setAuditLogs: (auditLogs) => set({ auditLogs }),

      updateUser: (id, updates) => set((state) => ({
        users: state.users.map((u) => 
          u.id === id ? { ...u, ...updates } : u
        ),
      })),

      addUser: (user) => set((state) => ({
        users: [...state.users, user],
      })),

      removeUser: (id) => set((state) => ({
        users: state.users.filter((u) => u.id !== id),
      })),
    }),
    {
      name: 'auth-system-storage',
      partialize: (state) => ({
        isAuthenticated: state.isAuthenticated,
        currentUser: state.currentUser,
      }),
    }
  )
)

// Mock data for development
export const mockUsers: User[] = [
  {
    id: 'owner_001',
    name: 'Admin Principal',
    role: 'owner',
    level: 100,
    status: 'active',
    createdAt: '2024-01-01T00:00:00Z',
    email: 'owner@example.com',
    identities: [
      { id: 1, channel: 'whatsapp', channelUserId: '+5511999999999', isPrimary: true, verified: true, createdAt: '2024-01-01T00:00:00Z' },
    ],
  },
  {
    id: 'admin_001',
    name: 'Maria Silva',
    role: 'admin',
    level: 50,
    status: 'active',
    createdAt: '2024-02-15T00:00:00Z',
    email: 'maria@example.com',
    identities: [
      { id: 2, channel: 'telegram', channelUserId: 'maria_silva', isPrimary: true, verified: true, createdAt: '2024-02-15T00:00:00Z' },
    ],
  },
  {
    id: 'mod_001',
    name: 'João Santos',
    role: 'moderator',
    level: 25,
    status: 'active',
    createdAt: '2024-03-10T00:00:00Z',
    identities: [
      { id: 3, channel: 'whatsapp', channelUserId: '+5511888888888', isPrimary: true, verified: true, createdAt: '2024-03-10T00:00:00Z' },
    ],
  },
  {
    id: 'member_001',
    name: 'Ana Costa',
    role: 'member',
    level: 10,
    status: 'active',
    createdAt: '2024-03-20T00:00:00Z',
    identities: [
      { id: 4, channel: 'discord', channelUserId: 'ana#1234', isPrimary: true, verified: true, createdAt: '2024-03-20T00:00:00Z' },
    ],
  },
  {
    id: 'guest_001',
    name: 'Visitante',
    role: 'guest',
    level: 0,
    status: 'active',
    createdAt: '2024-04-01T00:00:00Z',
    identities: [
      { id: 5, channel: 'whatsapp', channelUserId: '+5511777777777', isPrimary: true, verified: false, createdAt: '2024-04-01T00:00:00Z' },
    ],
  },
]

export const mockRoles: Role[] = [
  { name: 'owner', level: 100, permissions: ['*'], description: 'Proprietário do sistema com acesso total', userCount: 1 },
  { name: 'admin', level: 50, permissions: ['manage_users', 'manage_roles', 'view_users', 'pair_devices', 'view_audit_logs'], description: 'Administrador com poderes de gestão', userCount: 1 },
  { name: 'moderator', level: 25, permissions: ['chat', 'kick', 'mute', 'view_logs'], description: 'Moderador de grupos e conversas', userCount: 1 },
  { name: 'member', level: 10, permissions: ['chat', 'create_task', 'view_tasks'], description: 'Membro registrado', userCount: 1 },
  { name: 'guest', level: 0, permissions: ['chat_limited'], description: 'Visitante não registrado', userCount: 1 },
]

export const mockAuditLogs: AuditLog[] = [
  { id: 1, timestamp: '2024-04-01T10:30:00Z', action: 'USER_LOGIN', actorId: 'owner_001', actorRole: 'owner', targetId: 'owner_001', targetType: 'user', details: '{}', success: true },
  { id: 2, timestamp: '2024-04-01T10:35:00Z', action: 'ROLE_ASSIGNED', actorId: 'owner_001', actorRole: 'owner', targetId: 'member_001', targetType: 'user', details: '{"role": "member"}', success: true },
  { id: 3, timestamp: '2024-04-01T11:00:00Z', action: 'DEVICE_PAIRED', actorId: 'admin_001', actorRole: 'admin', targetId: 'admin_001', targetType: 'identity', details: '{"channel": "whatsapp"}', success: true },
  { id: 4, timestamp: '2024-04-01T11:15:00Z', action: 'PERMISSION_GRANTED', actorId: 'owner_001', actorRole: 'owner', targetId: 'moderator', targetType: 'role', details: '{"permission": "view_logs"}', success: true },
  { id: 5, timestamp: '2024-04-01T12:00:00Z', action: 'REGISTRATION_APPROVED', actorId: 'admin_001', actorRole: 'admin', targetId: 'member_001', targetType: 'user', details: '{}', success: true },
]
