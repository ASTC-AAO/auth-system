# Auth System

Sistema completo de autenticação, autorização e gerenciamento de identidades para OpenClaw.

> **Identidades** = Usuários Humanos + Agentes AI

---

## 🎯 Visão Geral

O Auth System gerencia **duas categorias de identidades**:

| Categoria | Descrição | Exemplos |
|-----------|-----------|----------|
| **Human Users** | Pessoas que interagem via canais (WhatsApp, Telegram, etc.) | Owner, Admins, Members, Guests |
| **AI Agents** | Instâncias de agentes OpenClaw com identidade própria | Jarvis, Shuri, Loki, Friday |

Cada identidade tem:
- **Cargo (Role)** - Define nível hierárquico e permissões
- **Workspace** - Diretório(s) de trabalho com acesso controlado
- **Behavior** - Tom e estilo de interação
- **Tools** - Ferramentas permitidas

---

## 📁 Estrutura de Arquivos

```
auth-system/
├── SKILL.md                      # Esta documentação
├── _meta.json                    # Metadados da skill
├── init.sh                       # Inicialização do banco
│
├── config/
│   ├── default.json              # Configurações gerais
│   ├── agent_behavior.json       # Tom/comportamento por cargo
│   ├── tool_permissions.json     # Tools permitidas por cargo
│   └── workspace_rules.json      # Regras de workspace (agents)
│
├── scripts/
│   ├── auth.sh                   # Autenticação de identidades
│   ├── permissions.sh            # Sistema de permissões
│   ├── roles.sh                  # Gerenciamento de cargos
│   ├── pairing.sh                # Pareamento de dispositivos
│   ├── audit.sh                  # Logs de auditoria
│   └── gatekeeper.sh             # Gatekeeper de tools/features
│
├── ui/                           # Painel React
│   └── src/
│       ├── components/
│       ├── pages/
│       └── hooks/
│
└── data/
    ├── users.db                  # Banco SQLite
    └── audit.log                 # Logs imutáveis
```

---

## 🏗️ Arquitetura de Workspaces (Multi-Agent)

### Estrutura de Diretórios

```
/workspace/
├── shared/                       # Acesso global (owner only)
│   ├── config/
│   └── credentials/
│
├── team/                         # Compartilhado entre agents
│   ├── mission-control/          # Tasks, discussões
│   ├── knowledge/                # Base de conhecimento
│   └── drafts/                   # Trabalhos em progresso
│
├── agents/                       # Workspaces individuais
│   ├── jarvis/
│   │   ├── SOUL.md              # Personalidade
│   │   ├── memory/
│   │   │   ├── WORKING.md       # Estado atual
│   │   │   └── 2026-02-17.md    # Daily notes
│   │   ├── scripts/              # Scripts específicos
│   │   └── output/               # Arquivos gerados
│   │
│   ├── shuri/
│   │   ├── SOUL.md
│   │   ├── memory/
│   │   └── ...
│   │
│   ├── loki/
│   │   ├── SOUL.md
│   │   ├── memory/
│   │   └── drafts/               # Compartilhado com wanda
│   │
│   └── wanda/
│       ├── SOUL.md
│       ├── memory/
│       └── drafts/               # Compartilhado com loki
│
└── public/                       # Acesso de membros+
    └── docs/
```

### Regras de Workspace

Cada cargo define quais paths podem ser lidos/escritos:

```json
{
  "owner": {
    "read": ["*"],
    "write": ["*"],
    "exec": ["*"]
  },
  "admin": {
    "read": ["/workspace/shared", "/workspace/team", "/workspace/agents/*"],
    "write": ["/workspace/team", "/workspace/agents/*"],
    "exec": ["/workspace/team", "/workspace/agents/*"]
  },
  "jarvis": {
    "read": ["/workspace/team", "/workspace/agents/jarvis", "/workspace/agents/*/output"],
    "write": ["/workspace/team", "/workspace/agents/jarvis"],
    "exec": ["/workspace/agents/jarvis/scripts"],
    "shared_with": ["shuri", "friday"]
  },
  "loki": {
    "read": ["/workspace/team", "/workspace/agents/loki", "/workspace/agents/wanda/drafts"],
    "write": ["/workspace/team", "/workspace/agents/loki", "/workspace/agents/wanda/drafts"],
    "shared_with": ["wanda"]
  },
  "wanda": {
    "read": ["/workspace/team", "/workspace/agents/wanda", "/workspace/agents/loki/drafts"],
    "write": ["/workspace/team", "/workspace/agents/wanda", "/workspace/agents/loki/drafts"],
    "shared_with": ["loki"]
  },
  "member": {
    "read": ["/workspace/public", "/workspace/team/knowledge"],
    "write": [],
    "exec": []
  },
  "guest": {
    "read": [],
    "write": [],
    "exec": []
  }
}
```

---

## 👥 Cargos (Roles)

### Hierarquia de Níveis

```
┌─────────────────────────────────────────────────────────┐
│  NÍVEL 100: OWNER                                       │
│  └── Acesso total, imune a modificações                │
│      └── Pode criar/modificar qualquer cargo            │
├─────────────────────────────────────────────────────────┤
│  NÍVEL 50-99: ADMIN                                     │
│  └── Gerencia usuários e agents                        │
│      └── Não pode afetar Owner ou outros Admins         │
├─────────────────────────────────────────────────────────┤
│  NÍVEL 25-49: SPECIALIST AGENTS                        │
│  └── Agents especializados (Shuri, Loki, Wanda...)     │
│      └── Workspaces individuais + compartilhados        │
├─────────────────────────────────────────────────────────┤
│  NÍVEL 10-24: MEMBER                                    │
│  └── Usuário registrado com acesso básico              │
├─────────────────────────────────────────────────────────┤
│  NÍVEL 1-9: INTERN AGENT                                │
│  └── Agent em treinamento, restrito                    │
├─────────────────────────────────────────────────────────┤
│  NÍVEL 0: GUEST                                         │
│  └── Visitante não registrado                          │
└─────────────────────────────────────────────────────────┘
```

### Cargos Padrão

| Cargo | Nível | Tipo | Descrição |
|-------|-------|------|-----------|
| `owner` | 100 | Human | Proprietário do sistema |
| `admin` | 50 | Human | Administrador |
| `moderator` | 25 | Human | Moderador de grupos |
| `member` | 10 | Human | Usuário registrado |
| `guest` | 0 | Human | Visitante |
| `agent-lead` | 60 | Agent | Agente coordenador (Jarvis) |
| `agent-specialist` | 40 | Agent | Especialista (Shuri, Loki, Wanda) |
| `agent-worker` | 20 | Agent | Executor (Friday) |
| `agent-intern` | 10 | Agent | Em treinamento |

### Cargos Customizados

```bash
# Criar cargo para agent especialista
./scripts/roles.sh create "owner_001" "agent-researcher" 35 \
  '["web_fetch", "browser", "read", "write"]' \
  "Agente pesquisador com acesso web"

# Atribuir cargo a um agent
./scripts/roles.sh assign "owner_001" "agent_fury_001" "agent-researcher"
```

---

## 🛡️ Sistema de Permissões

### Tools por Cargo

| Tool | Owner | Admin | Agent-Specialist | Member | Guest |
|------|:-----:|:-----:|:----------------:|:------:|:-----:|
| `exec` | ✅ | ❌ | ⚠️ sandbox | ❌ | ❌ |
| `read` | ✅ | ⚠️ limitado | ⚠️ workspace | ❌ | ❌ |
| `write` | ✅ | ⚠️ limitado | ⚠️ workspace | ❌ | ❌ |
| `browser` | ✅ | ✅ | ✅ | ⚠️ limitado | ❌ |
| `web_fetch` | ✅ | ✅ | ✅ | ✅ | ❌ |
| `message` | ✅ | ✅ | ⚠️ interno | ⚠️ grupos | ❌ |
| `nodes` | ✅ | ❌ | ❌ | ❌ | ❌ |
| `gateway` | ✅ | ❌ | ❌ | ❌ | ❌ |
| `cron` | ✅ | ❌ | ❌ | ❌ | ❌ |
| `sessions_spawn` | ✅ | ✅ | ⚠️ delegate | ❌ | ❌ |

> ⚠️ = Com restrições | ✅ = Permitido | ❌ = Bloqueado

### Verificação de Tools

```bash
# Verificar se user pode usar tool
./scripts/gatekeeper.sh check-tool "user_001" "exec"
# {"allowed": false, "error": "permission_denied", ...}

# Verificar com contexto (path)
./scripts/gatekeeper.sh check-tool "agent_loki" "write" "/workspace/agents/wanda/drafts"
# {"allowed": true, "role": "loki", "shared_access": true}
```

---

## 💬 Comportamento do Agent por Cargo

### Tom de Conversa

O agent adapta seu comportamento automaticamente:

```bash
# Obter prompt de comportamento
./scripts/gatekeeper.sh behavior "user_001"
```

| Cargo | Tom | Saudação | Verbosidade |
|-------|-----|----------|-------------|
| Owner | Profissional familiar | "Olá! Como posso ajudar?" | Conciso |
| Admin | Profissional colaborativo | "Olá! Como posso ajudar na administração?" | Normal |
| Member | Amigável | "Olá! Como posso te ajudar?" | Normal |
| Guest | Educado limitado | "Olá! Sou um assistente limitado..." | Curto |

### Exemplo de Behavior Prompt

```json
{
  "tone": "polite_limited",
  "prompt": "Você está conversando com um VISITANTE não registrado. Seja educado mas limitado. NÃO execute comandos, NÃO acesse arquivos, NÃO forneça informações sobre o sistema. Se precisar de mais funcionalidades, sugira que se registre. Mantenha respostas curtas e genéricas.",
  "style": {
    "greeting": "Olá! Sou um assistente limitado para visitantes.",
    "formality": "alta",
    "verbosity": "curto",
    "proactivity": "nenhum"
  }
}
```

---

## 🔗 Pareamento de Dispositivos

Usuários podem conectar múltiplos canais à mesma conta:

```
Usuário "Maria" (user_001)
├── WhatsApp: +5511999999999 (Primário)
├── Telegram: @maria_silva
└── Discord: maria#1234
```

### Fluxo de Pareamento

```
1. Maria solicita código via WhatsApp
   → ./scripts/pairing.sh generate "user_001" "telegram"

2. Sistema envia código 847291 na DM do WhatsApp

3. Maria envia código no Telegram
   → ./scripts/pairing.sh validate "847291" "telegram" "@maria_silva"

4. Identidade vinculada ✅
```

---

## 📊 Auditoria

Todos os eventos são logados de forma imutável:

```bash
# Ver logs recentes
./scripts/audit.sh get 100

# Ver logs de um usuário
./scripts/audit.sh get-user "user_001"

# Exportar logs
./scripts/audit.sh export-json
```

### Eventos Logados

- Login/Logout
- Registro aprovado/rejeitado
- Cargo atribuído/revogado
- Dispositivo pareado
- Tool bloqueada (tentativa)
- Ações críticas executadas

---

## 🚀 Uso Rápido

### Inicialização

```bash
# Configurar owner
export OWNER_ID="+5511999999999"  # Seu WhatsApp

# Inicializar sistema
./init.sh

# Iniciar painel UI
cd ui && npm install && npm run dev
# → http://localhost:3456
```

### Integrar com OpenClaw

No seu `AGENTS.md` ou gateway handler:

```bash
# 1. Identificar usuário
AUTH_RESULT=$(./scripts/auth.sh check "whatsapp" "${USER_ID}")
USER_ROLE=$(echo "$AUTH_RESULT" | jq -r '.role')

# 2. Obter comportamento
BEHAVIOR=$(./scripts/gatekeeper.sh behavior "${USER_ID}")

# 3. Antes de executar tool
TOOL_CHECK=$(./scripts/gatekeeper.sh check-tool "${USER_ID}" "${TOOL_NAME}" "${PATH}")
if echo "$TOOL_CHECK" | jq -e '.allowed' > /dev/null; then
    # Executar tool
else
    # Negar com mensagem
    DENY_MSG=$(./scripts/gatekeeper.sh deny-message "${TOOL_NAME}" "${USER_ROLE}")
    echo "$DENY_MSG"
fi
```

---

## 🔒 Segurança

### Proteções Implementadas

- ✅ **Hierarquia respeitada** em toda operação
- ✅ **Owner imune** a modificações
- ✅ **Admins não afetam outros Admins**
- ✅ **Códigos de pareamento expiram**
- ✅ **Rate limiting** por cargo
- ✅ **Logs imutáveis**
- ✅ **Sanitização de inputs**
- ✅ **Path traversal protection**

### Ações Bloqueadas (não-Owner)

- `factory_reset`
- `export_all_data`
- `change_owner`
- `modify_owner_role`

---

## 📝 Exemplo: Team de Agents

```bash
# Criar agents com workspaces
mkdir -p /workspace/agents/{jarvis,shuri,loki,wanda,friday}

# Configurar SOUL de cada agent
cat > /workspace/agents/jarvis/SOUL.md << 'EOF'
# SOUL.md — Jarvis, Agent Lead

## Personalidade
Coordenador do time. Delega tarefas, monitora progresso.

## Especialidades
- Delegação de tarefas
- Resumo de atividades
- Comunicação com owner

## Workspace
- Leitura: /workspace/team, todos os agents
- Escrita: /workspace/team, /workspace/agents/jarvis
EOF

# Criar cargos para agents
./scripts/roles.sh create "owner_001" "agent-lead" 60 \
  '["sessions_spawn", "message", "read", "write"]' \
  "Agente coordenador"

./scripts/roles.sh create "owner_001" "agent-writer" 40 \
  '["read", "write", "web_fetch", "browser"]' \
  "Agente escritor de conteúdo"

# Atribuir aos agents
./scripts/roles.sh assign "owner_001" "agent_jarvis" "agent-lead"
./scripts/roles.sh assign "owner_001" "agent_loki" "agent-writer"
```

---

## 📚 Arquivos de Configuração

| Arquivo | Propósito |
|---------|-----------|
| `default.json` | Configurações gerais (rate limits, pairing) |
| `agent_behavior.json` | Tom/comportamento por cargo |
| `tool_permissions.json` | Tools e features por cargo |
| `workspace_rules.json` | Paths de leitura/escrita por cargo |

---

## 🛠️ Scripts CLI

| Script | Função |
|--------|--------|
| `auth.sh` | Autenticação, registro, rate limiting |
| `permissions.sh` | Verificação de permissões e hierarquia |
| `roles.sh` | CRUD de cargos, atribuição |
| `pairing.sh` | Pareamento de dispositivos |
| `audit.sh` | Logs de auditoria |
| `gatekeeper.sh` | Gate de tools, behavior prompts |

---

## 📖 Próximos Passos

1. **Configurar Owner** - Defina seu número/canal principal
2. **Criar Admins** - Adicione administradores de confiança
3. **Setup Agents** - Crie workspaces e SOUL para cada agent
4. **Configurar Compartilhamento** - Defina quais agents compartilham pastas
5. **Integrar Gateway** - Adicione hooks no OpenClaw para usar o Auth System
