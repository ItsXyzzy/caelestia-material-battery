pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    function perfDegradationToString(p: int): string {
        switch (p) {
        case PerformanceDegradationReason.HighTemperature:
            return Tr.tr("The device is too hot");
        case PerformanceDegradationReason.LapDetected:
            return Tr.tr("The device is on a lap");
        default:
            return Tr.tr("Unknown reason");
        }
    }

    // Plugged in turns the tank green. Charging (current actually going in) adds the
    // pulse and the bolt, so a full battery or one held at a charge limit stays still.
    readonly property bool pluggedIn: UPower.displayDevice.isLaptopBattery && !UPower.onBattery
    readonly property bool charging: UPower.displayDevice.state === UPowerDeviceState.Charging
    readonly property bool full: UPower.displayDevice.state === UPowerDeviceState.FullyCharged || (pluggedIn && Math.round(UPower.displayDevice.percentage * 100) === 100)
    readonly property bool low: UPower.displayDevice.isLaptopBattery && UPower.onBattery && UPower.displayDevice.percentage <= lowThreshold
    readonly property real lowThreshold: 0.15

    readonly property color fillColour: pluggedIn ? Colours.palette.m3success : low ? Colours.palette.m3error : Colours.palette.m3secondary
    readonly property color trackColour: pluggedIn ? Colours.palette.m3successContainer : low ? Colours.palette.m3errorContainer : Colours.palette.m3secondaryContainer
    readonly property color onTrackAccent: pluggedIn ? Colours.palette.m3onSuccessContainer : low ? Colours.palette.m3onErrorContainer : Colours.palette.m3primary
    readonly property color onTrackText: pluggedIn ? Colours.palette.m3onSuccessContainer : low ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurface
    readonly property color onFillAccent: pluggedIn ? Colours.palette.m3onSuccess : low ? Colours.palette.m3onError : Colours.palette.m3primaryContainer
    readonly property color onFillText: pluggedIn ? Colours.palette.m3onSuccess : low ? Colours.palette.m3onError : Colours.palette.m3onSecondary

    // The pulse sweeps faster the harder it charges: about 20 W is normal speed,
    // clamped between half and double. Stepped so small wobbles don't change it.
    readonly property real chargeWatts: Math.abs(UPower.displayDevice.changeRate)
    readonly property int pulseDuration: {
        const ratio = Math.max(0.5, Math.min(2, 20 / Math.max(1, chargeWatts)));
        return Tokens.anim.durations.expressiveSlowEffects * 3 * Math.round(ratio * 4) / 4;
    }

    property real animPerc: UPower.displayDevice.percentage

    // true shows the clock time ("until 22:30") instead of the time left ("7h 12m left")
    readonly property bool useClockTime: false
    // "auto" follows the shell's clock setting, or use "12" / "24"
    readonly property string clockFormat: "auto"
    readonly property real widthScale: 1.4

    readonly property string timeLabel: {
        const dev = UPower.displayDevice;
        if (!dev.isLaptopBattery)
            return "";
        if (full)
            return Tr.tr("Full");
        // Plugged in but not charging, usually a charge limit.
        if (pluggedIn && !charging)
            return Tr.tr("Holding at %1").arg(Strings.percentOne(dev.percentage));

        const secs = UPower.onBattery ? dev.timeToEmpty : dev.timeToFull;
        if (secs <= 0)
            return "";

        if (useClockTime) {
            const end = Qt.formatDateTime(new Date(Date.now() + secs * 1000), (clockFormat === "auto" ? Units.twelveHourClock : clockFormat === "12") ? "h:mm A" : "HH:mm");
            return (UPower.onBattery ? Tr.tr("until %1") : Tr.tr("full at %1")).arg(end);
        }

        const h = Math.floor(secs / 3600);
        const m = Math.floor(secs / 60) % 60;
        const dur = h > 0 ? (m > 0 ? Tr.tr("%1h %2m").arg(h).arg(m) : Tr.tr("%1h").arg(h)) : Tr.tr("%1m").arg(Math.max(1, m));
        return (UPower.onBattery ? Tr.tr("%1 left") : Tr.tr("%1 to full")).arg(dur);
    }

    implicitWidth: Tokens.sizes.bar.batteryWidth * widthScale
    implicitHeight: mainCol.implicitHeight

    Behavior on animPerc {
        Anim {}
    }

    ColumnLayout {
        id: mainCol

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.medium

        StyledClippingRect {
            id: tank

            Layout.fillWidth: true
            Layout.preferredHeight: 120

            color: root.trackColour
            radius: Tokens.rounding.large

            Behavior on color {
                CAnim {
                    duration: Tokens.anim.durations.expressiveDefaultEffects
                }
            }

            TankContents {
                id: tankLayout

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium

                accentColour: root.onTrackAccent
                textColour: root.onTrackText

                Behavior on accentColour {
                    CAnim {
                        duration: Tokens.anim.durations.expressiveDefaultEffects
                    }
                }

                Behavior on textColour {
                    CAnim {
                        duration: Tokens.anim.durations.expressiveDefaultEffects
                    }
                }
            }

            StyledRect {
                id: fillRect

                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                implicitWidth: parent.width * root.animPerc

                color: root.fillColour
                radius: Tokens.rounding.extraSmall
                clip: true

                Behavior on color {
                    CAnim {
                        duration: Tokens.anim.durations.expressiveDefaultEffects
                    }
                }

                Rectangle {
                    id: pulse

                    visible: root.charging
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * 0.35
                    x: -width

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0
                            color: Qt.alpha("#ffffff", 0)
                        }
                        GradientStop {
                            position: 0.5
                            color: Qt.alpha("#ffffff", 0.22)
                        }
                        GradientStop {
                            position: 1
                            color: Qt.alpha("#ffffff", 0)
                        }
                    }

                    // Restarts itself after each sweep instead of looping, so a new
                    // pulseDuration takes effect on the next sweep rather than mid-way.
                    // Stops while the popout is hidden.
                    SequentialAnimation {
                        id: pulseAnim

                        readonly property bool shouldRun: root.charging && root.visible

                        onShouldRunChanged: {
                            if (shouldRun) {
                                restart();
                            } else {
                                stop();
                                pulse.x = -pulse.width;
                            }
                        }
                        onFinished: {
                            if (shouldRun)
                                start();
                        }
                        Component.onCompleted: {
                            if (shouldRun)
                                start();
                        }

                        NumberAnimation {
                            target: pulse
                            property: "x"
                            from: -pulse.width
                            to: fillRect.width
                            duration: root.pulseDuration
                            easing: Tokens.anim.expressiveSlowEffects
                        }
                        PauseAnimation {
                            duration: Tokens.anim.durations.expressiveSlowEffects
                        }
                    }
                }

                TankContents {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.margins: tankLayout.anchors.margins
                    width: tankLayout.width

                    accentColour: root.onFillAccent
                    textColour: root.onFillText

                    Behavior on accentColour {
                        CAnim {
                            duration: Tokens.anim.durations.expressiveDefaultEffects
                        }
                    }

                    Behavior on textColour {
                        CAnim {
                            duration: Tokens.anim.durations.expressiveDefaultEffects
                        }
                    }
                }
            }
        }

        Loader {
            Layout.alignment: Qt.AlignHCenter
            asynchronous: true

            active: PowerProfiles.degradationReason !== PerformanceDegradationReason.None

            sourceComponent: StyledRect {
                implicitWidth: child.implicitWidth + Tokens.padding.medium * 2
                implicitHeight: child.implicitHeight + Tokens.padding.large

                color: Colours.palette.m3error
                radius: Tokens.rounding.large

                Column {
                    id: child

                    anchors.centerIn: parent

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Tokens.spacing.small

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -font.pointSize / 10

                            text: "warning"
                            color: Colours.palette.m3onError
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            // TRANSLATORS: charger or thermal warning: the battery cannot draw full power
                            text: Tr.tr("Performance degraded")
                            color: Colours.palette.m3onError
                            font: Tokens.font.title.small
                        }

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -font.pointSize / 10

                            text: "warning"
                            color: Colours.palette.m3onError
                        }
                    }

                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: root.perfDegradationToString(PowerProfiles.degradationReason)
                        color: Colours.palette.m3onError
                    }
                }
            }
        }

        StyledRect {
            id: profiles

            property string current: {
                const p = PowerProfiles.profile;
                if (p === PowerProfile.PowerSaver)
                    return saver.icon;
                if (p === PowerProfile.Performance)
                    return perf.icon;
                return balance.icon;
            }

            Layout.alignment: Qt.AlignHCenter

            implicitWidth: saver.implicitHeight + balance.implicitHeight + perf.implicitHeight + Tokens.padding.medium * 2 + Tokens.spacing.largeIncreased * 2
            implicitHeight: Math.max(saver.implicitHeight, balance.implicitHeight, perf.implicitHeight) + Tokens.padding.small

            color: Colours.tPalette.m3surfaceContainer
            radius: Tokens.rounding.full

            StyledRect {
                id: indicator

                color: Colours.palette.m3primary
                radius: Tokens.rounding.full
                state: profiles.current

                states: [
                    State {
                        name: saver.icon

                        Fill {
                            item: saver
                        }
                    },
                    State {
                        name: balance.icon

                        Fill {
                            item: balance
                        }
                    },
                    State {
                        name: perf.icon

                        Fill {
                            item: perf
                        }
                    }
                ]

                transitions: Transition {
                    AnchorAnim {}
                }
            }

            Profile {
                id: saver

                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Tokens.padding.extraSmall

                profile: PowerProfile.PowerSaver
                icon: "energy_savings_leaf"
            }

            Profile {
                id: balance

                anchors.centerIn: parent

                profile: PowerProfile.Balanced
                icon: "balance"
            }

            Profile {
                id: perf

                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: Tokens.padding.extraSmall

                profile: PowerProfile.Performance
                icon: "rocket_launch"
            }
        }
    }

    component Fill: AnchorChanges {
        required property Item item

        target: indicator
        anchors.left: item.left
        anchors.right: item.right
        anchors.top: item.top
        anchors.bottom: item.bottom
    }

    component Profile: Item {
        required property string icon
        required property int profile

        implicitWidth: icon.implicitHeight + Tokens.padding.small
        implicitHeight: icon.implicitHeight + Tokens.padding.small

        StateLayer {
            radius: Tokens.rounding.full
            color: profiles.current === parent.icon ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
            onClicked: PowerProfiles.profile = parent.profile
        }

        MaterialIcon {
            id: icon

            anchors.centerIn: parent

            text: parent.icon
            fontStyle: Tokens.font.icon.large
            color: profiles.current === text ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
            fill: profiles.current === text ? 1 : 0

            Behavior on fill {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }

    component TankContents: ColumnLayout {
        id: contents

        required property color accentColour
        required property color textColour

        spacing: 0

        RowLayout {
            Layout.fillWidth: true

            MaterialIcon {
                Layout.leftMargin: -Tokens.padding.extraSmall
                text: UPower.displayDevice.isLaptopBattery ? "battery_full" : "bolt"
                color: contents.accentColour
                fontStyle: Tokens.font.icon.large
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: root.timeLabel
                color: contents.accentColour
                font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: UPower.displayDevice.isLaptopBattery ? Tr.tr("Battery") : Tr.tr("Power")
            color: contents.textColour
            font: Tokens.font.body.medium
        }

        Item {
            Layout.fillHeight: true
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: Tokens.spacing.extraSmall

            MaterialIcon {
                text: "bolt"
                color: contents.accentColour
                fontStyle: Tokens.font.icon.large
                fill: 1

                scale: root.charging ? 1 : 0
                opacity: root.charging ? 1 : 0

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.FastEffects
                    }
                }
            }

            StyledText {
                visible: UPower.displayDevice.isLaptopBattery
                text: Strings.percentOne(UPower.displayDevice.percentage)
                color: contents.accentColour
                font: Tokens.font.headline.medium
            }
        }
    }
}
