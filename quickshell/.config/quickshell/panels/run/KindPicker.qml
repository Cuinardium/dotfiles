import qs.components
import qs.services
import qs.services.launcher

// Which agent to start: Claude Code, OpenCode or pi.
ChipGroup {
    id: root

    filled: true
    options: Agents.kinds.map(kind => ({
                value: kind,
                agent: kind,
                name: Agents.kindNames[kind],
                label: kind === "claude" ? "Claude" : Agents.kindNames[kind]
            }))
    current: AgentsLaunch.kind
    onPicked: kind => AgentsLaunch.pick(kind)
}
