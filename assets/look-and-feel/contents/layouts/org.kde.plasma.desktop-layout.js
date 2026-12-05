// SPDX-License-Identifier: MIT
// Invoked by Plasma on an empty layout. Existing layouts are not rebuilt.
var panel = new Panel();
panel.screen = 0;
panel.location = "bottom";
panel.alignment = "center";
panel.lengthMode = "fit";
panel.height = 32;
panel.floating = true;
panel.hiding = "dodgewindows";

panel.addWidget("org.kde.plasma.kicker");

var tasks = panel.addWidget("org.kde.plasma.icontasks");
if (tasks) {
    tasks.currentConfigGroup = ["General"];
    tasks.writeConfig("launchers",
                      "applications:org.kde.dolphin.desktop,applications:com.mitchellh.ghostty.desktop");
}

panel.addWidget("org.kde.plasma.systemtray");

var clock = panel.addWidget("org.kde.plasma.digitalclock");
if (clock) {
    clock.currentConfigGroup = ["Appearance"];
    clock.writeConfig("showDate", false);
}
