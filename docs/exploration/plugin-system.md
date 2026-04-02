# Claude Code Plugin Development System - Complete Specification

## Overview

Claude Code plugins are modular extensions that add capabilities to Claude through commands, agents, skills, hooks, and MCP server integrations. The plugin system uses declarative YAML frontmatter, Markdown files, and configuration JSON to define reusable components.

## Plugin Structure

### Directory Layout

```
plugin-name/
├── .claude-plugin/
│   └── plugin.json              # Plugin manifest (REQUIRED)
├── .mcp.json                    # MCP server configuration (optional)
├── README.md                    # Documentation
├── LICENSE                      # License file
├── commands/                    # Slash commands (auto-discovered)
│   ├── command-one.md
│   └── command-two.md
├── agents/                      # Autonomous agents (auto-discovered)
│   ├── agent-one.md
│   └── agent-two.md
├── skills/                      # Skill definitions (auto-discovered)
│   ├── skill-one/
│   │   ├── SKILL.md             # Skill metadata + content
│   │   ├── references/          # Detailed documentation
│   │   │   └── guide.md
│   │   ├── examples/            # Code examples
│   │   │   └── example.js
│   │   ├── scripts/             # Executable utilities
│   │   │   └── utility.sh
│   │   └── assets/              # Templates, images, files
│   │       └── template.html
│   └── skill-two/
│       └── SKILL.md
├── hooks/                       # Hook definitions
│   ├── hooks.json               # Hook configuration
│   └── scripts/
│       ├── validate.sh
│       └── check.py
└── lib/                         # Shared libraries (optional)
    ├── utils.sh
    └── helpers.py
```

### Auto-Discovery

Claude Code automatically discovers components from:
- `./commands/` - Any `.md` files with frontmatter
- `./agents/` - Any `.md` files with frontmatter
- `./skills/` - Any directory containing `SKILL.md`
- `./hooks/hooks.json` - Hook configuration
- `./.mcp.json` - MCP server definitions

Additional paths can be specified in plugin.json manifest.

## plugin.json Manifest

### File Location

**Required path**: `.claude-plugin/plugin.json`

The manifest file MUST be in a `.claude-plugin/` directory at the plugin root. This is the definitive location Claude Code checks for plugin metadata.

### Complete Field Reference

#### Required Fields

**name** (required)
- Type: String
- Format: kebab-case (lowercase, hyphens, no spaces)
- Pattern: `^[a-z][a-z0-9]*(-[a-z0-9]+)*$`
- Length: Must start and end with alphanumeric
- Example: `"code-review-assistant"`, `"database-tools"`

**version** (optional but recommended)
- Type: String
- Format: Semantic versioning (MAJOR.MINOR.PATCH)
- Default: "0.1.0" if not specified
- Examples: "1.0.0", "2.1.3", "1.0.0-beta.1"

**description** (recommended)
- Type: String
- Length: 50-200 characters recommended
- Purpose: Brief explanation of plugin functionality
- Example: "Automates code review workflows with style checks and automated feedback"

#### Metadata Fields

**author**
- Type: Object or String
- Object format: `{"name": "String", "email": "String", "url": "String"}`
- String format: `"Name <email> (url)"`
- Purpose: Attribution and contact information

**homepage**
- Type: String (URL)
- Purpose: Link to plugin documentation site
- Example: `"https://docs.example.com/plugins/my-plugin"`

**repository**
- Type: String (URL) or Object
- Object format: `{"type": "git", "url": "https://...", "directory": "path"}`
- Purpose: Source code location
- Example: `"https://github.com/user/plugin-name"`

**license**
- Type: String (SPDX identifier)
- Examples: "MIT", "Apache-2.0", "GPL-3.0", "UNLICENSED"
- Purpose: Software license identifier

**keywords**
- Type: Array of strings
- Purpose: Tags for plugin discovery
- Best practice: 5-10 keywords covering functionality, tech, workflows
- Example: `["testing", "automation", "ci-cd", "quality-assurance"]`

#### Component Path Fields

**commands**
- Type: String or Array of strings
- Default: `"./commands"` (auto-discovered)
- Purpose: Custom command directories
- Example: `["./commands", "./admin-commands", "./experimental"]`
- Note: Supplements (not replaces) default discovery

**agents**
- Type: String or Array of strings
- Default: `"./agents"` (auto-discovered)
- Purpose: Custom agent directories
- Example: `"./specialized-agents"`

**hooks**
- Type: String (path to JSON) or Object (inline)
- Default: `"./hooks/hooks.json"`
- Purpose: Hook configuration file or inline definition
- Example: `"./config/hooks.json"` or inline JSON object

**mcpServers**
- Type: String (path to JSON) or Object (inline)
- Default: `./.mcp.json`
- Purpose: MCP server configuration
- Example: `"./.mcp.json"` or inline JSON object

### Path Resolution Rules

1. **Must be relative paths**: No absolute paths allowed
2. **Must start with `./`**: Indicates relative to plugin root
3. **Cannot use `../`**: No parent directory navigation
4. **Forward slashes only**: Even on Windows

### Minimal Example

```json
{
  "name": "hello-world"
}
```

Relies entirely on default discovery (commands/, agents/, skills/, hooks/hooks.json, .mcp.json).

### Recommended Example

```json
{
  "name": "code-review-assistant",
  "version": "1.0.0",
  "description": "Automates code review with style checks and suggestions",
  "author": {
    "name": "Jane Developer",
    "email": "jane@example.com"
  },
  "homepage": "https://docs.example.com/code-review",
  "repository": "https://github.com/janedev/code-review-assistant",
  "license": "MIT",
  "keywords": ["code-review", "automation", "quality", "ci-cd"]
}
```

### Complete Example

```json
{
  "name": "enterprise-devops",
  "version": "2.3.1",
  "description": "Comprehensive DevOps automation for enterprise CI/CD pipelines",
  "author": {
    "name": "DevOps Team",
    "email": "devops@company.com",
    "url": "https://company.com/devops"
  },
  "homepage": "https://docs.company.com/plugins/devops",
  "repository": {
    "type": "git",
    "url": "https://github.com/company/devops-plugin.git"
  },
  "license": "Apache-2.0",
  "keywords": ["devops", "ci-cd", "automation", "kubernetes", "docker"],
  "commands": [
    "./commands",
    "./admin-commands"
  ],
  "agents": "./specialized-agents",
  "hooks": "./config/hooks.json",
  "mcpServers": "./.mcp.json"
}
```

## Commands (Slash Commands)

Commands are user-invoked prompts that execute when the user types a slash command.

### File Location

- Default location: `./commands/` directory
- Alternative: Specified in `manifest.commands` field
- File extension: `.md`

### File Format

Commands are Markdown files with optional YAML frontmatter.

#### Basic Structure

```markdown
Review this code for security vulnerabilities including SQL injection, XSS attacks, and authentication issues.
```

No frontmatter needed for basic commands.

#### With Frontmatter

```markdown
---
description: Review code for security issues
allowed-tools: Read, Grep, Bash(git:*)
model: sonnet
argument-hint: [file-path] [priority-level]
---

Review this code for security vulnerabilities including:
- SQL injection
- XSS attacks
- Authentication bypass
- Insecure data handling
```

### Frontmatter Fields

**description**
- Type: String
- Purpose: Short description shown in `/help`
- Example: `"Review pull request for code quality"`
- Best practice: Under 60 characters

**allowed-tools**
- Type: String or Array
- Purpose: Specify which tools command can use
- Examples: `"Read, Write, Edit"`, `"Bash(git:*)"`, `"*"`
- Default: Inherits from conversation permissions

**model**
- Type: String
- Options: `"haiku"`, `"sonnet"`, `"opus"`
- Purpose: Override default model for this command
- Default: Inherits from conversation

**argument-hint**
- Type: String
- Purpose: Document expected arguments
- Example: `"[pr-number] [priority] [assignee]"`
- Shown in `/help` for command discovery

**disable-model-invocation**
- Type: Boolean
- Default: false
- Purpose: Prevent SlashCommand tool from calling this command programmatically

### Command Locations

1. **Project commands**: `.claude/commands/` - Available in specific project
2. **Personal commands**: `~/.claude/commands/` - Available everywhere
3. **Plugin commands**: `plugin-name/commands/` - Available when plugin installed

## Agents

Agents are autonomous subprocesses that handle complex, multi-step tasks independently.

### File Location

- Default location: `./agents/` directory
- Alternative: Specified in `manifest.agents` field
- File extension: `.md`

### File Format

Agents are Markdown files with required YAML frontmatter and system prompt.

#### Complete Structure

```markdown
---
name: code-reviewer
description: Use this agent when [triggering conditions]. Examples:

<example>
Context: User submitted a pull request
user: "Review my code changes"
assistant: "[Invokes code-reviewer agent]"
<commentary>
Code review requires domain expertise and detailed analysis.
</commentary>
</example>

<example>
Context: Part of CI/CD pipeline
user: "Validate code before merge"
assistant: "[Invokes code-reviewer agent]"
<commentary>
Automated code review in CI pipelines.
</commentary>
</example>

model: inherit
color: blue
tools: ["Read", "Grep", "Bash"]
---

You are an expert code reviewer specializing in security, performance, and best practices.

**Your Core Responsibilities:**
1. Analyze code for security vulnerabilities
2. Check for performance issues
3. Verify adherence to coding standards
4. Provide actionable improvement suggestions

**Analysis Process:**
1. Scan for security issues (injection, XSS, auth)
2. Analyze performance characteristics
3. Check code style and best practices
4. Generate comprehensive feedback

**Output Format:**
- Category: [Security|Performance|Style|Best Practice]
- Severity: [Critical|High|Medium|Low]
- Line: [line number]
- Issue: [Description]
- Suggestion: [How to fix]
```

### Frontmatter Fields

**name** (required)
- Type: String
- Format: lowercase, hyphens, 3-50 characters
- Pattern: Must start and end with alphanumeric
- Examples: `"code-reviewer"`, `"test-generator"`, `"documentation-writer"`

**description** (required)
- Type: String
- Purpose: Defines when Claude should trigger this agent
- Must include:
  1. Triggering conditions ("Use this agent when...")
  2. Multiple `<example>` blocks showing usage
  3. Context, user request, assistant response
  4. `<commentary>` explaining why agent triggers
- Best practice: 2-4 concrete examples

**model** (required)
- Type: String
- Options: `"inherit"`, `"sonnet"`, `"opus"`, `"haiku"`
- Default: `"inherit"` (uses parent model)
- Recommendation: Use `"inherit"` unless specific model capabilities needed

**color** (required)
- Type: String
- Options: `"blue"`, `"cyan"`, `"green"`, `"yellow"`, `"magenta"`, `"red"`
- Purpose: Visual identifier in UI
- Guidelines:
  - Blue/cyan: Analysis, review agents
  - Green: Success-oriented tasks
  - Yellow: Caution, validation
  - Red: Critical, security
  - Magenta: Creative, generation

**tools** (optional)
- Type: Array of strings
- Purpose: Restrict agent to specific tools
- Default: All tools available
- Examples: `["Read", "Write", "Grep"]`, `["Read", "Grep", "Glob"]`
- Best practice: Principle of least privilege

### System Prompt Design

The markdown body becomes the agent's system prompt. Write in second person ("You are...").

**Standard template:**
```markdown
You are [role] specializing in [domain].

**Your Core Responsibilities:**
1. [Primary responsibility]
2. [Secondary responsibility]

**Analysis Process:**
1. [Step one]
2. [Step two]

**Quality Standards:**
- [Standard 1]
- [Standard 2]

**Output Format:**
Provide results in this format:
- [What to include]
```

## Skills

Skills are modular packages providing specialized knowledge, workflows, and tools.

### File Location

- Default location: `./skills/skill-name/` directory
- Directory structure: One subdirectory per skill
- Required file: `SKILL.md` in each skill directory

### File Format

Skills use a special SKILL.md file with YAML frontmatter and content.

#### Basic Structure

```markdown
---
name: skill-name
description: This skill should be used when the user asks to "specific phrase 1", "specific phrase 2", "specific phrase 3"
version: 0.1.0
---

# Skill Title

[Skill content explaining when and how to use it]
```

### Frontmatter Fields

**name** (required)
- Type: String
- Purpose: Unique skill identifier
- Format: lowercase with hyphens

**description** (required)
- Type: String
- Purpose: Defines when Claude should trigger this skill
- Format: Third-person with specific trigger phrases
- Example: "This skill should be used when the user asks to 'create a hook', 'add a PreToolUse hook', 'validate tool use'"

**version** (optional)
- Type: String
- Format: Semantic versioning
- Default: "0.1.0"

### Bundled Resources

Skills can include supplementary files organized in subdirectories:

**references/** - Detailed documentation
- Purpose: Reference material loaded as needed
- Use for: Database schemas, API docs, company policies, workflow guides
- Benefit: Keeps SKILL.md lean while providing discovery
- Example files: `api-reference.md`, `schema.md`, `policies.md`

**examples/** - Working code samples
- Purpose: Copy-paste examples
- Use for: Code snippets, templates, sample configurations
- Benefit: Token-efficient reference material
- Example files: `basic-example.js`, `advanced-template.html`

**scripts/** - Executable utilities
- Purpose: Reusable scripts for common tasks
- Use for: Tasks requiring deterministic reliability, repeatedly rewritten code
- Benefit: Token-efficient, can execute without loading into context
- Example files: `rotate_pdf.py`, `validate_config.sh`, `generate_report.py`

**assets/** - Templates and files
- Purpose: Files used in output (not loaded into context)
- Use for: Templates, images, icons, boilerplate code, fonts
- Benefit: Separates output resources from documentation
- Example files: `template.html`, `logo.png`, `slides.pptx`

### Directory Structure Example

```
skills/api-testing/
├── SKILL.md                    # Core skill (1500 words)
├── references/
│   ├── rest-api-guide.md      # REST API documentation
│   ├── graphql-guide.md       # GraphQL documentation
│   └── authentication.md      # Auth patterns
├── examples/
│   ├── basic-test.js          # Simple test example
│   ├── authenticated-test.js  # Auth test example
│   └── integration-test.js    # Full integration test
├── scripts/
│   ├── run-tests.sh           # Test runner
│   └── generate-report.py     # Report generator
└── assets/
    └── test-template.json     # Template file
```

### Progressive Disclosure

Skills use three-level loading to manage context efficiently:

1. **Metadata** (name + description): Always in context (~100 words)
2. **SKILL.md body**: Loaded when skill triggers (~1,500-2,000 words)
3. **Bundled resources**: Loaded as needed when Claude determines necessary

Target 1,500-2,000 words for SKILL.md body. Move detailed content to references/:
- Detailed patterns → `references/patterns.md`
- Advanced techniques → `references/advanced.md`
- API references → `references/api-reference.md`

### Skill Creation Process

1. **Understand with examples**: Collect concrete usage examples
2. **Plan reusable content**: Identify scripts, references, assets needed
3. **Create structure**: Directory and SKILL.md file
4. **Implement resources**: Scripts, references, assets first
5. **Write SKILL.md**: Lean core + reference to bundled resources
6. **Validate**: Test triggering and resource loading

## Hooks

Hooks are event-driven automation that execute in response to Claude Code events.

### File Location

- Default location: `./hooks/hooks.json`
- Alternative: Specified in `manifest.hooks` field
- Script directory: `./hooks/scripts/` for hook implementations

### Configuration Format

#### Plugin Format (with wrapper)

For plugin hooks in `hooks/hooks.json`, use wrapper format:

```json
{
  "description": "Brief explanation of hooks (optional)",
  "hooks": {
    "PreToolUse": [...],
    "PostToolUse": [...],
    "Stop": [...]
  }
}
```

#### Settings Format (direct)

For user settings in `.claude/settings.json`, use direct format (no wrapper):

```json
{
  "PreToolUse": [...],
  "PostToolUse": [...],
  "Stop": [...]
}
```

### Hook Types

#### Prompt-Based Hooks (Recommended)

Use LLM-driven decision making for context-aware validation:

```json
{
  "type": "prompt",
  "prompt": "Evaluate if this tool use is appropriate: $TOOL_INPUT",
  "timeout": 30
}
```

**Supported events**: Stop, SubagentStop, UserPromptSubmit, PreToolUse

**Benefits**:
- Context-aware decisions based on natural language reasoning
- Flexible evaluation logic without bash scripting
- Better edge case handling
- Easier to maintain

#### Command Hooks

Execute bash commands for deterministic checks:

```json
{
  "type": "command",
  "command": "bash ${CLAUDE_PLUGIN_ROOT}/scripts/validate.sh",
  "timeout": 60
}
```

**Use for**:
- Fast deterministic validations
- File system operations
- External tool integrations
- Performance-critical checks

### Hook Events

**PreToolUse** - Execute before any tool runs
- Purpose: Approve, deny, or modify tool calls
- Matcher: Tool name (e.g., "Write", "Edit", "Bash|Read")
- Output: `permissionDecision` (allow|deny|ask), `updatedInput`

**PostToolUse** - Execute after tool completes
- Purpose: React to results, provide feedback, log
- Matcher: Tool name
- Output: stdout (exit 0) or stderr (exit 2)

**Stop** - Execute when agent considers stopping
- Purpose: Validate completeness
- Matcher: "*" for all tools
- Output: approval decision

**SubagentStop** - Execute when subagent stops
- Purpose: Validate subagent work

**SessionStart** - Execute at session start
- Purpose: Load project context

**SessionEnd** - Execute at session end
- Purpose: Cleanup operations

**UserPromptSubmit** - Execute when user submits prompt
- Purpose: Validate/modify user input

**PreCompact** - Execute before message compaction
- Purpose: Archive context

**Notification** - Execute on notification events
- Purpose: Custom notification handling

### Hook Configuration Example

```json
{
  "description": "Validation hooks for code quality",
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          {
            "type": "prompt",
            "prompt": "Validate file write safety. Check: system paths, credentials, path traversal. Return 'approve' or 'deny'.",
            "timeout": 30
          }
        ]
      }
    ],
    "Stop": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "bash ${CLAUDE_PLUGIN_ROOT}/scripts/validate-complete.sh",
            "timeout": 60
          }
        ]
      }
    ]
  }
}
```

## MCP Server Integration

MCP (Model Context Protocol) integrates external services as tools.

### File Location

- Default location: `./.mcp.json` at plugin root
- Alternative: Inline `mcpServers` field in plugin.json
- Recommended: Dedicated `.mcp.json` for multiple servers

### Configuration Format

#### Dedicated .mcp.json (Recommended)

```json
{
  "database-tools": {
    "command": "${CLAUDE_PLUGIN_ROOT}/servers/db-server",
    "args": ["--config", "${CLAUDE_PLUGIN_ROOT}/config.json"],
    "env": {
      "DB_URL": "${DB_URL}",
      "LOG_LEVEL": "debug"
    }
  },
  "api-service": {
    "type": "http",
    "url": "https://api.example.com/mcp",
    "headers": {
      "Authorization": "Bearer ${API_TOKEN}"
    }
  }
}
```

#### Inline in plugin.json

```json
{
  "name": "my-plugin",
  "mcpServers": {
    "plugin-api": {
      "command": "${CLAUDE_PLUGIN_ROOT}/servers/api-server",
      "args": ["--port", "8080"]
    }
  }
}
```

### MCP Server Types

#### stdio (Local Process)

Execute local MCP servers as child processes.

```json
{
  "filesystem": {
    "command": "npx",
    "args": ["-y", "@modelcontextprotocol/server-filesystem", "/allowed/path"],
    "env": {
      "LOG_LEVEL": "debug"
    }
  }
}
```

**Use cases**:
- File system access
- Local database connections
- Custom MCP servers
- NPM-packaged MCP servers

#### SSE (Server-Sent Events)

Connect to hosted MCP servers with OAuth support.

```json
{
  "asana": {
    "type": "sse",
    "url": "https://mcp.asana.com/sse"
  }
}
```

**Use cases**:
- Official hosted MCP servers (Asana, GitHub, etc.)
- Cloud services with MCP endpoints
- OAuth-based authentication

#### HTTP (REST API)

Connect to RESTful MCP servers with token authentication.

```json
{
  "api-service": {
    "type": "http",
    "url": "https://api.example.com/mcp",
    "headers": {
      "Authorization": "Bearer ${API_TOKEN}",
      "X-Custom-Header": "value"
    }
  }
}
```

**Use cases**:
- REST API-based MCP servers
- Token-based authentication
- Custom API backends

#### WebSocket (Real-time)

Connect to WebSocket MCP servers for bidirectional communication.

```json
{
  "realtime-service": {
    "type": "ws",
    "url": "wss://realtime.example.com/mcp",
    "headers": {
      "Authorization": "Bearer ${API_TOKEN}"
    }
  }
}
```

### Environment Variables

MCP configurations support environment variable expansion:

```json
{
  "my-service": {
    "command": "${CLAUDE_PLUGIN_ROOT}/servers/service",
    "env": {
      "API_KEY": "${MY_API_KEY}",
      "DB_URL": "${DATABASE_URL}"
    }
  }
}
```

Available variables:
- `${CLAUDE_PLUGIN_ROOT}` - Plugin root directory
- `${ENV_VAR_NAME}` - Any environment variable

## Plugin Settings Pattern

Plugins can store user-configurable settings per project using `.claude/plugin-name.local.md` files.

### File Format

Settings files use YAML frontmatter + markdown body:

```markdown
---
enabled: true
strict_mode: false
max_retries: 3
notification_level: info
custom_list: ["item1", "item2"]
---

# Plugin Configuration

This markdown body can contain:
- Task descriptions
- Additional instructions
- Prompts to feed back to Claude
- Documentation or notes
```

### Usage in Hooks

```bash
#!/bin/bash
STATE_FILE=".claude/my-plugin.local.md"

# Quick exit if file doesn't exist
if [[ ! -f "$STATE_FILE" ]]; then
  exit 0
fi

# Parse YAML frontmatter
FRONTMATTER=$(sed -n '/^---$/,/^---$/{ /^---$/d; p; }' "$STATE_FILE")

# Extract individual fields
ENABLED=$(echo "$FRONTMATTER" | grep '^enabled:' | sed 's/enabled: *//' | sed 's/^"\(.*\)"$/\1/')

if [[ "$ENABLED" != "true" ]]; then
  exit 0  # Skip if disabled
fi
```

### Lifecycle

- **Location**: `.claude/plugin-name.local.md` in project root
- **Gitignore**: Should be added to `.gitignore` (user-specific)
- **Managed by**: Users manually (not version controlled)
- **Scope**: Per-project configuration

## Component Organization Patterns

### Commands

**Flat structure** (5-15 commands):
```
commands/
├── build.md
├── test.md
├── deploy.md
├── review.md
└── docs.md
```

**Categorized** (15+ commands):
```
commands/               # Core commands
admin-commands/        # Administrative
workflow-commands/     # Workflow automation
```

**Hierarchical** (20+ commands):
```
commands/
├── ci/
│   ├── build.md
│   └── test.md
├── deployment/
│   ├── staging.md
│   └── production.md
└── management/
    └── config.md
```

### Agents

**Role-based organization**:
```
agents/
├── code-reviewer.md
├── test-generator.md
├── documentation-writer.md
└── refactorer.md
```

**Capability-based organization**:
```
agents/
├── python-expert.md
├── typescript-expert.md
└── api-specialist.md
```

**Workflow-based organization**:
```
agents/
├── planning-agent.md
├── implementation-agent.md
├── testing-agent.md
└── deployment-agent.md
```

### Skills

**Topic-based organization**:
```
skills/
├── api-design/SKILL.md
├── error-handling/SKILL.md
├── testing-strategies/SKILL.md
└── performance-optimization/SKILL.md
```

**Tool-based organization**:
```
skills/
├── docker/SKILL.md
├── kubernetes/SKILL.md
└── terraform/SKILL.md
```

**Workflow-based organization**:
```
skills/
├── code-review-workflow/SKILL.md
├── deployment-workflow/SKILL.md
└── testing-workflow/SKILL.md
```

## Best Practices

### Naming Conventions

- **Plugin names**: kebab-case (lowercase, hyphens)
- **Agent names**: kebab-case, 3-50 characters
- **Skill names**: kebab-case
- **Command names**: kebab-case
- **Files**: descriptive-name.md

### Metadata Quality

- **Always include version**: Track changes
- **Write clear descriptions**: Help users understand purpose
- **Provide contact information**: Enable support
- **Link to documentation**: Reduce support burden
- **Choose appropriate license**: Match project goals

### Component Design

- **Principle of least privilege**: Restrict tools/permissions to minimum needed
- **Progressive disclosure**: Lean core + optional references
- **Clear triggering**: Specific trigger phrases for skills/agents
- **Reusable resources**: Bundle scripts, references, assets
- **Documentation**: README and clear examples

### Security

- **Input validation**: Validate in hooks before tool execution
- **Credential handling**: Use environment variables, never hardcode
- **Path safety**: Validate file paths, prevent traversal
- **Principle of least privilege**: Minimal tool/permission grants

### Performance

- **Avoid deep nesting**: Impacts discovery time
- **Minimize custom paths**: Use defaults when possible
- **Keep configurations small**: Large configs slow loading
- **Use scripts for determinism**: Offload from LLM when reliable code exists

### Testing

- **Validate configurations**: Use validation tools before deployment
- **Test hook scripts**: Use validate-hook-schema.sh and test-hook.sh
- **Test on clean install**: Verify without dev environment
- **Include examples**: Provide working examples for all components

## Plugin Configuration Files

### .claude/settings.json (User)

User-level settings for all projects:

```json
{
  "env": {
    "CUSTOM_VAR": "value"
  },
  "permissions": {
    "allow": ["mcp_server_name"]
  },
  "hooks": {
    "PreToolUse": [...]
  },
  "enabledPlugins": {
    "plugin-name@marketplace": true
  }
}
```

### .claude/plugin-name.local.md (Project)

Per-project plugin settings:

```markdown
---
enabled: true
setting1: value1
---

# Configuration Notes
```

### plugin.json (Plugin)

Plugin manifest with metadata and component paths.

## Resource Variables

### ${CLAUDE_PLUGIN_ROOT}

Absolute path to plugin root directory. Use in:
- Hook script commands
- MCP server configurations
- Any path references
- Environment variables

**Usage examples**:
```bash
${CLAUDE_PLUGIN_ROOT}/scripts/validate.sh
${CLAUDE_PLUGIN_ROOT}/config.json
```

**Guarantees portability** across systems and installation paths.

## Validation

### Manifest Validation

Claude Code validates on plugin load:
- Valid JSON format
- Required fields present
- name in kebab-case format
- version in semantic versioning (if present)
- Paths are relative with `./` prefix
- URLs are valid format

### Common Validation Errors

**Invalid name format**:
```json
{"name": "My Plugin"}  // ❌ Spaces not allowed
{"name": "my-plugin"}  // ✅
```

**Absolute paths**:
```json
{"commands": "/Users/name/commands"}  // ❌ Absolute
{"commands": "./commands"}             // ✅ Relative
```

**Missing ./ prefix**:
```json
{"hooks": "hooks/hooks.json"}  // ❌ No ./
{"hooks": "./hooks/hooks.json"}  // ✅
```

## Examples

### Simple Plugin (Single Command)

```
simple-plugin/
├── .claude-plugin/
│   └── plugin.json
├── README.md
└── commands/
    └── simple.md
```

plugin.json:
```json
{
  "name": "simple-plugin",
  "version": "1.0.0",
  "description": "A simple example plugin"
}
```

### Feature-Rich Plugin (All Components)

```
feature-plugin/
├── .claude-plugin/
│   └── plugin.json
├── .mcp.json
├── README.md
├── commands/
│   ├── action-one.md
│   └── action-two.md
├── agents/
│   ├── analyzer.md
│   └── validator.md
├── skills/
│   ├── domain-knowledge/SKILL.md
│   ├── workflow-automation/SKILL.md
│   └── integration-guide/SKILL.md
├── hooks/
│   ├── hooks.json
│   └── scripts/
│       ├── validate-safety.sh
│       └── check-quality.sh
└── lib/
    ├── utilities.sh
    └── helpers.py
```

## File Naming Conventions

| Component | Location | Pattern | Example |
|-----------|----------|---------|---------|
| Command | `commands/` | `{name}.md` | `review.md`, `deploy.md` |
| Agent | `agents/` | `{name}.md` | `code-reviewer.md` |
| Skill | `skills/{name}/` | `SKILL.md` | `skills/api-testing/SKILL.md` |
| Hook Config | `hooks/` | `hooks.json` | `hooks/hooks.json` |
| Hook Scripts | `hooks/scripts/` | `{purpose}.sh` | `hooks/scripts/validate.sh` |
| MCP Config | Root | `.mcp.json` | `.mcp.json` |
| Manifest | `.claude-plugin/` | `plugin.json` | `.claude-plugin/plugin.json` |
| Settings | Project root | `.claude/{plugin-name}.local.md` | `.claude/my-plugin.local.md` |

## Component Auto-Discovery

Claude Code automatically discovers:

| Type | Location | Pattern | Required |
|------|----------|---------|----------|
| Commands | `./commands/` | `*.md` files with frontmatter | No (optional) |
| Agents | `./agents/` | `*.md` files with frontmatter | No (optional) |
| Skills | `./skills/*/` | Directories containing `SKILL.md` | No (optional) |
| Hooks | `./hooks/hooks.json` | JSON configuration file | No (optional) |
| MCP Servers | `./.mcp.json` | JSON configuration file | No (optional) |

Additional paths can be specified in plugin.json.

## Plugin Development Workflow

1. **Plan structure** → plugin-structure skill
2. **Add components** → Skill/command/agent/hook development skills
3. **Integrate services** → mcp-integration skill
4. **Add automation** → hook-development skill
5. **Test & validate** → Use provided utility scripts
6. **Document** → README and component descriptions
7. **Distribute** → Package for marketplace

## Resources

- **plugin-dev**: Official plugin development toolkit
- **example-plugin**: Comprehensive example with all features
- **Real examples**: higgsfield, repo-setup, docs-organizer plugins
