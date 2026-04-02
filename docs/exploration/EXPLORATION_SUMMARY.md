# Claude Code Plugin System - Exploration Summary

## Exploration Completed

This exploration examined the Claude Code plugin development system through examination of:

1. **Plugin structure and manifest** - `.claude-plugin/plugin.json` specification
2. **Component types** - Commands, Agents, Skills, Hooks, MCP Servers
3. **Configuration patterns** - YAML frontmatter, directory layouts, auto-discovery
4. **Official documentation** - plugin-dev toolkit with 7 specialized skills
5. **Real-world examples** - higgsfield, repo-setup, docs-organizer plugins
6. **Settings and configuration** - Per-project and user-level configuration patterns

## Key Findings

### Plugin Manifest (plugin.json)

- **Location**: `.claude-plugin/plugin.json` (REQUIRED)
- **Required fields**: `name` (kebab-case)
- **Metadata fields**: version, description, author, homepage, repository, license, keywords
- **Component paths**: commands, agents, hooks, mcpServers (optional, supplement defaults)
- **Path rules**: Must be relative, start with `./`, no `../`, forward slashes only

### Components

#### Commands (Slash Commands)
- Location: `./commands/` (auto-discovered)
- Format: Markdown with optional YAML frontmatter
- Frontmatter: description, allowed-tools, model, argument-hint
- Purpose: User-invoked prompts stored for reuse

#### Agents
- Location: `./agents/` (auto-discovered)
- Format: Markdown with REQUIRED YAML frontmatter
- Frontmatter: name, description (with examples), model, color, tools
- Purpose: Autonomous subprocesses for complex multi-step tasks
- Key field: description with `<example>` blocks for reliable triggering

#### Skills
- Location: `./skills/skill-name/` with `SKILL.md` (auto-discovered)
- Format: Markdown with YAML frontmatter
- Frontmatter: name, description, version
- Bundled resources: references/, examples/, scripts/, assets/
- Purpose: Specialized knowledge packages with progressive disclosure

#### Hooks
- Location: `./hooks/hooks.json` (auto-discovered)
- Format: JSON with wrapper structure for plugins
- Hook types: Prompt-based (recommended), Command-based
- Events: PreToolUse, PostToolUse, Stop, SubagentStop, SessionStart, SessionEnd, UserPromptSubmit, PreCompact, Notification
- Purpose: Event-driven automation and validation

#### MCP Servers
- Location: `./.mcp.json` (auto-discovered)
- Format: JSON server configurations
- Types: stdio (local), SSE (hosted), HTTP (REST), WebSocket (real-time)
- Purpose: Integrate external services and APIs as tools

### Auto-Discovery System

Claude Code automatically discovers:
- All `.md` files in `./commands/` directory
- All `.md` files in `./agents/` directory
- All directories with `SKILL.md` in `./skills/` directory
- Hook configuration from `./hooks/hooks.json`
- MCP servers from `./.mcp.json`

Additional paths can be specified in plugin.json `commands`, `agents`, `hooks`, `mcpServers` fields.

### Settings Pattern

- File: `.claude/plugin-name.local.md` in project root
- Format: YAML frontmatter + markdown body
- Purpose: Per-project plugin configuration and state
- Lifecycle: User-managed, typically in .gitignore
- Access: Read from hooks, commands, agents via sed/grep parsing

### Official Toolkit (plugin-dev)

The `plugin-dev@claude-plugins-official` plugin provides 7 specialized skills:

1. **plugin-structure** - Directory layout and manifest configuration
2. **command-development** - Slash command creation
3. **agent-development** - Autonomous agent design
4. **skill-development** - Skill packages with progressive disclosure
5. **hook-development** - Event-driven automation
6. **mcp-integration** - Model Context Protocol integration
7. **plugin-settings** - Configuration pattern for per-project settings

Plus utility scripts for validation (validate-hook-schema.sh, test-hook.sh, etc.)

### Real-World Examples

**higgsfield plugin**:
- 5 skills: soul-id, soul-image, dop-video, speak-video, ai-influencer
- 1 agent: higgsfield-generator for async workflow
- 1 script directory for shared utilities
- Demonstrates: Complex API integration, async workflows, skill bundling

**repo-setup plugin**:
- 2 skills with templates: setup-repo, setup-github
- 2 commands: setup-repo, setup-github
- 3 hooks with markdown-based definitions
- Demonstrates: Template organization, hook usage, command patterns

**example-plugin**:
- .claude-plugin/plugin.json with minimal metadata
- .mcp.json with example HTTP server
- Legacy commands/ format and preferred skills/ format
- Demonstrates: All component types, best practices

## Key Insights

### Design Philosophy

1. **Declarative Configuration**: JSON manifests, YAML frontmatter, markdown files
2. **Progressive Disclosure**: Minimal metadata always loaded, details on-demand
3. **Auto-Discovery**: Sensible defaults with customizable paths
4. **Environment Variables**: ${CLAUDE_PLUGIN_ROOT}, ${ENV_VAR} for portability
5. **Separation of Concerns**: Commands (user), agents (autonomous), skills (knowledge), hooks (automation)

### Best Practices

1. **Naming**: kebab-case for all identifiers
2. **Paths**: Always relative with ./ prefix, use ${CLAUDE_PLUGIN_ROOT}
3. **Metadata**: Include version, description, author for distribution
4. **Resources**: Bundle scripts, references, examples in skills
5. **Validation**: Use provided utilities before deployment
6. **Security**: Validate inputs in hooks, use env vars for credentials

### File Organization

Most flexible to least flexible:
- Simple plugins: Single plugin.json, default directories (minimal)
- Feature plugins: Commands, agents, skills, hooks (recommended)
- Enterprise plugins: Categorized directories, multiple paths, shared libraries (advanced)

## Documentation Created

**File**: `/Users/dennisonbertram/Develop/research-harnesses/docs/exploration/plugin-system.md`

**Contents** (1203 lines):
- Complete plugin.json specification
- Commands, agents, skills, hooks, MCP integration
- Configuration patterns and file formats
- Component organization patterns
- Best practices and security guidelines
- Resource variables and validation
- Example configurations
- Plugin development workflow

This document serves as a complete reference for the Claude Code plugin development system, covering everything from directory structure through advanced patterns.
