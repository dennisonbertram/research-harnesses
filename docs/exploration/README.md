# Claude Code Plugin System Research

This directory contains comprehensive documentation of the Claude Code plugin development system, based on thorough exploration of the system's architecture, components, and real-world implementations.

## Contents

### 1. plugin-system.md (1203 lines)
**Complete Plugin Development Specification**

This is the primary reference document covering:
- Plugin structure and directory layouts
- plugin.json manifest specification (all fields, validation rules)
- Commands (slash commands) - format, frontmatter, organization
- Agents - structure, triggering, system prompts
- Skills - SKILL.md format, bundled resources, progressive disclosure
- Hooks - event types, configuration formats, execution
- MCP Server integration - all server types (stdio, SSE, HTTP, WebSocket)
- Plugin settings pattern - .claude/plugin-name.local.md usage
- Component organization patterns - multiple real-world layouts
- Best practices and security guidelines
- Resource variables and validation rules
- Example configurations and workflows

**Best for**: Implementation reference, understanding all plugin capabilities

### 2. EXPLORATION_SUMMARY.md (152 lines)
**High-Level Overview**

Provides a condensed summary of findings:
- Key findings about each component type
- Auto-discovery system overview
- Settings pattern explanation
- Official toolkit (plugin-dev) skills
- Real-world examples (higgsfield, repo-setup, example-plugin)
- Design philosophy and best practices

**Best for**: Quick reference, understanding the big picture

## How to Use These Documents

### For Plugin Development
1. Start with **EXPLORATION_SUMMARY.md** to understand the overall architecture
2. Reference **plugin-system.md** for detailed specifications
3. Look at example sections for specific implementations

### For Component-Specific Work

**Creating Commands**: See "Commands (Slash Commands)" section
- YAML frontmatter fields
- File location and naming
- Best practices for user-invoked prompts

**Creating Agents**: See "Agents" section
- Required YAML fields (name, description with examples)
- System prompt design patterns
- Triggering conditions and color selection

**Creating Skills**: See "Skills" section
- SKILL.md format
- Bundled resources (references, examples, scripts, assets)
- Progressive disclosure pattern

**Setting Up Hooks**: See "Hooks" section
- Event types and matchers
- Prompt-based vs command-based hooks
- Hook configuration JSON structure

**Integrating MCP Servers**: See "MCP Server Integration" section
- All server types and configurations
- Environment variable usage
- Authentication patterns

**Per-Project Settings**: See "Plugin Settings Pattern" section
- .claude/plugin-name.local.md format
- YAML frontmatter parsing in bash
- Usage from hooks, commands, agents

### For Plugin Architecture Decisions

**Small Plugins** (~5 commands):
- Use default directories only
- Minimal plugin.json
- See "Simple Plugin" example

**Feature-Rich Plugins** (mixed components):
- Categorize commands if more than 15
- Organize agents by role/capability
- Use skills with bundled resources
- See "Feature-Rich Plugin" example

**Enterprise Plugins** (100+ files):
- Use hierarchical organization
- Multiple custom paths
- Shared lib/ directory
- See "Component Organization Patterns"

## Key System Insights

### Auto-Discovery
Claude Code automatically finds components without manifest entries:
- `./commands/*.md` - Slash commands
- `./agents/*.md` - Autonomous agents
- `./skills/*/SKILL.md` - Skills
- `./hooks/hooks.json` - Hook configuration
- `./.mcp.json` - MCP servers

Additional paths specified in plugin.json supplement (not replace) defaults.

### Relative Paths
All paths must be:
- Relative (no absolute paths)
- Start with `./` prefix
- Use forward slashes (even on Windows)
- Can reference `${CLAUDE_PLUGIN_ROOT}` for portability

### Component Types & Purposes

| Type | User-Invoked | Autonomous | Purpose |
|------|--------------|-----------|---------|
| Commands | Yes | No | Reusable slash commands |
| Agents | No | Yes | Multi-step autonomous work |
| Skills | No | No | Knowledge packages (used by Claude/agents) |
| Hooks | No | No | Event automation & validation |
| MCP | No | No | External service tools |

### Frontmatter Styles

**Commands** (optional):
```yaml
---
description: Short help text
allowed-tools: Read, Bash
model: sonnet
argument-hint: [arg1] [optional-arg]
---
```

**Agents** (required):
```yaml
---
name: agent-identifier
description: Use this agent when... Examples: <example>...</example>
model: inherit
color: blue
tools: ["Read", "Write"]
---
```

**Skills** (required):
```yaml
---
name: skill-identifier
description: This skill should be used when the user asks to "trigger phrase 1", "trigger phrase 2"
version: 0.1.0
---
```

## Resource Files

Explored plugins demonstrating these concepts:

- **higgsfield**: Complex API integration with async workflows
- **repo-setup**: Template organization, hooks, GitHub integration
- **example-plugin**: All component types, best practices
- **plugin-dev**: Official toolkit with 7 specialized skills

Each plugin in `/Users/dennisonbertram/.claude/plugins/` shows real-world implementations.

## Common Patterns

### Reading Plugin Settings (Bash)
```bash
STATE_FILE=".claude/plugin-name.local.md"
[[ ! -f "$STATE_FILE" ]] && exit 0

FRONTMATTER=$(sed -n '/^---$/,/^---$/{ /^---$/d; p; }' "$STATE_FILE")
ENABLED=$(echo "$FRONTMATTER" | grep '^enabled:' | sed 's/enabled: *//')
[[ "$ENABLED" != "true" ]] && exit 0
```

### Path Portability
Always use: `${CLAUDE_PLUGIN_ROOT}/relative/path`
Never use: `/Users/name/plugin/absolute/path`

### Hook Output Format
```json
{
  "hookSpecificOutput": {
    "permissionDecision": "allow|deny|ask",
    "updatedInput": {"field": "modified_value"}
  },
  "systemMessage": "Explanation for Claude"
}
```

## Validation Rules

**plugin.json**:
- Valid JSON syntax
- name in kebab-case format
- Paths relative with `./` prefix
- URLs valid format
- version in semver (if present)

**Commands/Agents/Skills**:
- Markdown format
- YAML frontmatter valid
- Required fields present
- Trigger phrases specific and clear

**Hooks**:
- Valid JSON structure
- Event types match supported list
- Matchers valid (tool names or "*")
- Timeouts numeric

## Additional Resources

The official **plugin-dev** toolkit provides:
- 7 specialized skills for different aspects
- Utility scripts (validate-hook-schema.sh, test-hook.sh, etc.)
- Complete examples in references/ directories
- Proven patterns from production plugins

Access via: `/Users/dennisonbertram/.claude/plugins/marketplaces/claude-plugins-official/plugins/plugin-dev/`

## Next Steps

For creating a new plugin:
1. Review "Plugin Structure" section in plugin-system.md
2. Create `.claude-plugin/plugin.json`
3. Create default directories (commands/, agents/, skills/, etc.)
4. Implement components using component-specific sections
5. Reference example configurations
6. Validate using provided utilities
7. Test in Claude Code with `cc --plugin-dir /path/to/plugin`

---

**Documentation Generated**: March 31, 2026
**Total Content**: 1,355 lines across 2 documents
**Source**: Thorough exploration of `/Users/dennisonbertram/.claude/plugins/` and official plugin-dev toolkit
