import QtQuick

// One of the bar's script modules, joined to its panel: the clock, the
// computer and the battery have panels of their own, the rest a tooltip.
ScriptModule {
    required property string modelData
    required property var panels   // module name -> panel, and "tip" for the rest

    conf: BarConfig.cfg[modelData]
    popup: panels[modelData] ?? panels.tip
    Component.onCompleted: {
        // a panel that can open without a hover needs to know its module
        if (panels[modelData] && panels[modelData].home !== undefined)
            panels[modelData].home = this;
    }
}
