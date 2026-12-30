import qs.components
import qs.services.launcher

// The launcher's modes, each with the prefix that types its way there.
ChipGroup {
    id: root

    function cycle(step: int): void {
        const n = root.options.length;
        Launcher.setMode(root.options[(root.currentIndex + step + n) % n].value);
    }

    options: [
        { value: "apps", icon: "apps", label: qsTr("Apps"), hint: "" },
        { value: "agents", icon: "smart_toy", label: qsTr("Agents"), hint: ">" },
        { value: "clipboard", icon: "content_paste", label: qsTr("Clipboard"), hint: ";" },
        { value: "calc", icon: "calculate", label: qsTr("Calc"), hint: "=" }
    ]
    current: Launcher.mode
    onPicked: mode => {
        if (mode !== Launcher.mode)
            Launcher.setMode(mode);
    }
}
