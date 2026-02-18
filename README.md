# Auth System

> **Authentication, Authorization & Permissions for OpenClaw AI Agents**

[![Version](https://img.shields.io/badge/version-1.0.0-blue.svg)](https://github.com/ASTC-AAO/auth-system)
[![License](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
[![Security](https://img.shields.io/badge/security-Zero%20Trust%20Compliant-brightgreen.svg)](VETTING_REPORT.md)
[![OpenClaw](https://img.shields.io/badge/openclaw-%3E%3D1.0.0-purple.svg)](https://openclaw.ai)

---

## Overview

**Auth System** is a comprehensive authentication and authorization skill for OpenClaw, designed to manage both human users and AI agents with granular permissions, role-based access control, and secure workspace management.

### Key Features

- 🔐 **User Authentication** - Multi-channel authentication for humans and AI agents
- 👥 **Dynamic Role System** - Discord-style roles with only 3 fixed roles (owner, admin, guest)
- 🛡️ **Permission System** - Tool gating and workspace access control per role
- 🤖 **Agent Behaviors** - Configurable tone, conversation style, and restrictions per agent
- 📁 **Workspace Management** - Isolated workspaces with sharing rules between agents
- 📊 **Admin Panel UI** - Modern React dashboard with "warm and editorial" aesthetic
- 🔒 **Security Hardened** - SQL injection protection, path traversal prevention, atomic transactions
- 📝 **Audit Logging** - Immutable logs with sensitive data masking

---

## Table of Contents

- [Installation](#installation)
- [Quick Start](#quick-start)
- [Architecture](#architecture)
- [Role System](#role-system)
- [Permissions](#permissions)
- [Agent Behaviors](#agent-behaviors)
- [Workspace Management](#workspace-management)
- [Admin Panel](#admin-panel)
- [Security](#security)
- [API Reference](#api-reference)
- [Configuration](#configuration)
- [Contributing](#contributing)
- [License](#license)

---

## Installation

### Prerequisites

- OpenClaw >= 1.0.0
- SQLite3
- jq (JSON processor)
- OpenSSL (for hashing)

### Install via ClawHub

```bash
npx clawhub install auth-system
```

### Manual Installation

```bash
cd ~/.openclaw/workspace/skills
git clone https://github.com/ASTC-AAO/auth-system.git
cd auth-system
./init.sh
```

---

## Quick Start

### 1. Initialize the Database

```bash
export OWNER_ID="your-user-id"  # Your WhatsApp number, email, or unique ID
./init.sh
```

### 2. Start the Admin Panel

```bash
cd ui
npm install
npm run dev
# Open http://localhost:3456
```

### 3. Basic Operations

```bash
# Check if user is authenticated
./scripts/auth.sh check "whatsapp" "+5511999999999"

# Create a custom role
./scripts/roles.sh create "$OWNER_ID" "moderator" 25 '["moderation"]' "Content Moderator"

# Check tool permission
./scripts/gatekeeper.sh check-tool "user-123" "exec" "/some/path"

# Get agent behavior prompt
./scripts/gatekeeper.sh behavior "agent-jarvis"
```

---

## Architecture

```
auth-system/
├── SKILL.md                    # Skill documentation
├── _meta.json                  # Metadata and configuration
├── init.sh                     # Database initialization
├── VETTING_REPORT.md           # Security audit report
│
├── config/
│   ├── default.json            # Default settings
│   ├── agent_behavior.json     # Agent personality configs
│   ├── tool_permissions.json   # Tool access per role
│   └── workspace_rules.json    # Path access per role
│
├── scripts/
│   ├── security.sh             # Security functions module
│   ├── auth.sh                 # Authentication operations
│   ├── permissions.sh          # Permission checking
│   ├── roles.sh                # Role management
│   ├── pairing.sh              # Device pairing
│   ├── audit.sh                # Audit logging
│   └── gatekeeper.sh           # Tool gating + workspace access
│
├── data/
│   ├── users.db                # SQLite database
│   └── audit.log               # Audit log file
│
└── ui/                         # React Admin Panel
    └── src/
        ├── pages/              # Dashboard, Users, Agents, etc.
        ├── components/         # Layout, Sidebar, Header
        └── hooks/              # useAuth hook
```

### Database Schema

| Table | Purpose |
|-------|---------|
| `users` | Human users with roles and status |
| `identities` | Multi-channel identity mapping |
| `roles` | Dynamic role definitions |
| `pairing_codes` | Device pairing codes |
| `audit_log` | Immutable action logs |
| `pending_registrations` | Registration approvals |
| `settings` | System configuration |
| `rate_limits` | Rate limiting counters |

---

## Role System

### Fixed Roles (Cannot be deleted)

| Role | Level | Description |
|------|-------|-------------|
| **owner** | 100 | Full access, immune to modifications |
| **admin** | 50 | User management, cannot affect other admins |
| **guest** | 0 | Restricted access, default for new users |

### Dynamic Roles (Custom)

Create custom roles with specific permissions:

```bash
# Create a new role
./scripts/roles.sh create "owner-id" "agent-lead" 60 '["coordination"]' "Team Coordinator"

# Add tool permission to role
./scripts/roles.sh add-tool "owner-id" "agent-lead" "browser"

# Set workspace paths
./scripts/roles.sh set-workspace "owner-id" "agent-lead" "read" '["/workspace/team", "/workspace/shared"]'

# Delete a role
./scripts/roles.sh delete "owner-id" "obsolete-role"
```

### Role Hierarchy Rules

1. **Owner is immune** - No one can modify the owner
2. **Admin limitation** - Admins cannot affect other admins
3. **Level-based** - Higher levels can manage lower levels
4. **Self-modification** - Users can only modify their own attributes (within limits)

---

## Permissions

### Tool Permissions

Control which OpenClaw tools each role can use:

| Tool | Description |
|------|-------------|
| `exec` | Execute shell commands |
| `read` | Read files |
| `write` | Write files |
| `browser` | Control browser |
| `web_fetch` | Fetch web content |
| `message` | Send messages |
| `sessions_spawn` | Spawn sub-agents |
| `nodes` | Control paired nodes |
| `gateway` | Gateway management |
| `canvas` | Canvas operations |
| `cron` | Cron job management |
| `tts` | Text-to-speech |
| `process` | Process management |

```bash
# Check if user can use a tool
./scripts/gatekeeper.sh check-tool "user-123" "exec" "/path/to/command"

# Get all allowed tools for a role
./scripts/gatekeeper.sh get-tools "agent-jarvis"
```

### Workspace Permissions

Control file system access per role:

```json
{
  "read": ["/workspace/public", "/workspace/shared"],
  "write": ["/workspace/agents/@self"],
  "exec": ["/workspace/scripts"],
  "forbidden": ["/config", "/data", "/workspace/agents"]
}
```

- `@self` is replaced with the agent's ID at runtime
- Path traversal attempts (`../`) are blocked
- Forbidden paths override read/write/exec permissions

---

## Agent Behaviors

Configure how AI agents communicate based on their role:

### Behavior Properties

| Property | Values | Description |
|----------|--------|-------------|
| `tone` | professional, friendly, technical, casual | Communication style |
| `greeting` | string | Custom greeting message |
| `verbosity` | concise, normal, detailed | Response length |
| `proactivity` | passive, reactive, proactive | Initiative level |
| `restrictions` | string[] | Topics/actions to avoid |

### Example Behavior

```json
{
  "agent-lead": {
    "tone": "professional",
    "greeting": "Hello! I'm your team coordinator. How can I assist you today?",
    "verbosity": "normal",
    "proactivity": "proactive",
    "expertise": ["coordination", "planning", "delegation"],
    "restrictions": ["Cannot access user credentials", "Cannot modify system config"]
  }
}
```

### Get Behavior Prompt

```bash
# Get behavior prompt for agent
./scripts/gatekeeper.sh behavior "agent-jarvis"

# Output: Formatted prompt to inject into agent's system message
```

---

## Workspace Management

### Workspace Structure

```
/workspace/
├── public/           # Accessible to all roles
├── shared/           # Shared between agents
├── team/             # Team collaboration
└── agents/
    ├── jarvis/       # Agent-specific workspace
    ├── friday/       # @self resolves to this
    └── shuri/
```

### Workspace Rules

```bash
# Check path access
./scripts/gatekeeper.sh check-path "agent-jarvis" "/workspace/team/docs" "read"

# Create agent workspace
./scripts/gatekeeper.sh create-workspace "jarvis" "agent-lead"

# Set sharing rule
./scripts/roles.sh set-sharing "owner-id" "jarvis" "friday" "read"
```

### Sharing Rules

Agents can share parts of their workspace with other agents:

```json
{
  "sharing": {
    "rules": [
      {
        "from": "jarvis",
        "to": "friday",
        "paths": ["/workspace/agents/jarvis/reports"],
        "permissions": ["read"]
      }
    ]
  }
}
```

---

## Admin Panel

A modern React dashboard for managing the auth system.

### Features

- **Dashboard** - System overview with statistics
- **Users** - Manage human users and their roles
- **Agents** - AI agent management with Creator Wizard
- **Roles** - Create and manage custom roles
- **Permissions** - Configure tool and workspace permissions
- **Workspaces** - Visualize and manage agent workspaces
- **Audit Logs** - View action history
- **Settings** - System configuration

### Running the Admin Panel

```bash
cd ui
npm install
npm run dev
# Open http://localhost:3456
```

### Building for Production

```bash
cd ui
npm run build
# Static files in ui/dist/
```

### UI Design

The admin panel uses a "warm and editorial" aesthetic, inspired by newspaper dashboards:

- Clean typography with good hierarchy
- Warm color palette (amber accents)
- Card-based layouts
- Subtle shadows and borders
- Responsive design

---

## Security

### Zero Trust Compliance

This skill implements all 5 Zero Trust principles:

| Principle | Implementation |
|-----------|----------------|
| **Never Trust, Always Verify** | All inputs sanitized before use |
| **Least Privilege Access** | Role hierarchy with minimal permissions |
| **Assume Breach** | Audit logging, soft delete, transactions |
| **Verify Explicitly** | JSON responses with explicit checks |
| **Micro-Segmentation** | Workspace isolation per agent |

### Security Functions

```bash
# Located in scripts/security.sh

escape_sql <input>        # Prevent SQL injection
escape_id <input>         # Validate IDs (alphanumeric only)
validate_path <path>      # Prevent path traversal
sanitize_path <path>      # Remove dangerous elements
mask_sensitive <data>     # Mask sensitive data in logs
db_transaction <db> <sql> # Execute in atomic transaction
```

### Attack Vector Tests

All penetration tests passed:

| Attack | Result |
|--------|--------|
| SQL Injection | ✅ BLOCKED |
| Path Traversal | ✅ BLOCKED |
| JSON Injection | ✅ BLOCKED |
| Command Injection | ✅ BLOCKED |
| Privilege Escalation | ✅ BLOCKED |

### Security Metrics

- **125+** sanitization calls across all scripts
- **19** transaction blocks for atomic operations
- **14** security functions in dedicated module
- **0** network calls (100% local)
- **0** hardcoded secrets

See [VETTING_REPORT.md](VETTING_REPORT.md) for full security audit.

---

## API Reference

### auth.sh

```bash
# Register a new user
./scripts/auth.sh register <channel> <user_id> [name] [email]

# Check if user is authenticated
./scripts/auth.sh check <channel> <user_id>

# Get user info
./scripts/auth.sh get <channel> <user_id>

# Update user
./scripts/auth.sh update <channel> <user_id> <field> <value>

# Deactivate user
./scripts/auth.sh deactivate <channel> <user_id>

# Rate limiting
./scripts/auth.sh rate-limit <user_id> <channel>
```

### roles.sh

```bash
# Create role
./scripts/roles.sh create <actor_id> <name> <level> <permissions> <description>

# Assign role to user
./scripts/roles.sh assign <actor_id> <target_id> <role>

# Revoke role
./scripts/roles.sh revoke <actor_id> <target_id>

# List roles
./scripts/roles.sh list

# Delete role
./scripts/roles.sh delete <actor_id> <role>

# Add tool to role
./scripts/roles.sh add-tool <actor_id> <role> <tool>

# Set workspace paths
./scripts/roles.sh set-workspace <actor_id> <role> <type> <paths_json>
```

### gatekeeper.sh

```bash
# Check tool access
./scripts/gatekeeper.sh check-tool <user_id> <tool> [path]

# Check path access
./scripts/gatekeeper.sh check-path <user_id> <path> <read|write|exec>

# Get behavior prompt
./scripts/gatekeeper.sh behavior <user_id>

# Get allowed tools
./scripts/gatekeeper.sh get-tools <user_id>

# Create agent workspace
./scripts/gatekeeper.sh create-workspace <agent_id> <role>

# Remove agent workspace
./scripts/gatekeeper.sh remove-workspace <agent_id>
```

### pairing.sh

```bash
# Generate pairing code
./scripts/pairing.sh generate <user_id> <channel>

# Validate pairing code
./scripts/pairing.sh validate <code> <channel> <device_id>

# List paired devices
./scripts/pairing.sh list <user_id>

# Revoke device
./scripts/pairing.sh revoke <user_id> <identity_id>
```

### audit.sh

```bash
# Log action
./scripts/audit.sh log <action> <actor_id> <actor_role> <target_id> <target_type> <details> [success]

# Get logs
./scripts/audit.sh get [limit] [offset]

# Get logs for user
./scripts/audit.sh user <user_id> [limit]
```

---

## Configuration

### default.json

System-wide settings:

```json
{
  "registration": {
    "default_role": "guest",
    "require_approval": true,
    "custom_fields": ["name", "email", "phone"]
  },
  "pairing": {
    "code_expiry_minutes": 10,
    "max_devices_per_user": 5
  },
  "audit": {
    "retention_days": 90,
    "mask_sensitive": true
  },
  "rate_limits": {
    "default": { "minute": 5, "hour": 20 }
  }
}
```

### tool_permissions.json

Tool access per role:

```json
{
  "tools": {
    "exec": {
      "risk_level": "critical",
      "allowed_for": ["owner"],
      "description": "Execute shell commands"
    },
    "browser": {
      "risk_level": "high",
      "allowed_for": ["owner", "admin", "agent-lead"],
      "description": "Control browser"
    }
  }
}
```

### workspace_rules.json

Path access per role:

```json
{
  "roles": {
    "guest": {
      "read": ["/workspace/public"],
      "write": [],
      "exec": [],
      "forbidden": ["/workspace/agents", "/config", "/data"]
    }
  }
}
```

---

## Contributing

Contributions are welcome! Please read our contributing guidelines before submitting PRs.

### Development Setup

```bash
git clone https://github.com/ASTC-AAO/auth-system.git
cd auth-system
./init.sh
cd ui && npm install
```

### Running Tests

```bash
# Security tests
./scripts/security.sh test

# Integration tests
./scripts/gatekeeper.sh test
```

---

## License

MIT License - see [LICENSE](LICENSE) for details.

---

## Author

**Lia** ([@lia-astc](https://github.com/lia-astc))

Organization: [ASTC-AAO](https://github.com/ASTC-AAO)

---

## Links

- [GitHub Repository](https://github.com/ASTC-AAO/auth-system)
- [ClawHub Page](https://clawhub.ai/lia-astc/auth-system)
- [Security Audit Report](VETTING_REPORT.md)
- [OpenClaw Documentation](https://docs.openclaw.ai)

---

<p align="center">
  <strong>Auth System</strong> - Secure authentication for AI agents
  <br>
  Made with ❤️ for OpenClaw
</p>
