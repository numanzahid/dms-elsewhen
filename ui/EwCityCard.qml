import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "../Model.js" as Model
import "Greetings.js" as Greet

// One city: name and offset, the time, weather, who is there, the date (or a
// greeting in the local language while hovered) and the daylight strip.
Rectangle {
    id: card

    // The row from Model.rows() plus isLocal, zoneIndex, key, place, temp, kind.
    property var r: ({})
    property bool hour24: false
    property double nowMs: 0
    property real moonPhase: 0
    property var profiles: ({})
    property double profileStamp: 0
    property bool focused: false
    property bool dragging: false
    property bool editingPeople: false
    property real shiftY: 0
    property bool animateShift: true
    property bool canRemove: false
    property bool canMoveUp: false
    // Omarchy layout: temperature then icon, the date and the zone on a second line.
    property bool omarchy: false

    signal removeRequested()
    signal moveUpRequested()
    signal editPeopleRequested()
    signal peopleCommitted(string text)
    signal peopleCancelled()
    signal setHereRequested()
    signal scrubStarted(real fraction)
    signal scrubMoved(real fraction)
    signal scrubEnded()
    signal moonShowRequested()
    signal dragStarted()
    signal dragMoved(real offset)
    signal dragEnded()
    signal tapped()

    readonly property bool hovered: hover.hovered
    readonly property var people: r.people || []
    // "" greets in the city's own language; a language key forces that one.
    property string greetingLang: ""
    // False keeps the date on hover instead of a greeting.
    property bool greetingEnabled: true
    readonly property var greeting: (!r.ready || !greetingEnabled) ? null
        : (greetingLang !== "" ? Greet.greetingIn(greetingLang, r.hour) : Greet.greeting(r.id, r.hour))

    readonly property string weatherIcon: ({ sunny: "wb_sunny", partly: "partly_cloudy_day", cloudy: "cloud",
                                             rain: "rainy", snow: "ac_unit" })[r.kind] || "cloud"

    // Name the language only when it is the city's own and not English: when you
    // picked the language yourself, or it is English, the label tells you nothing.
    property bool greetingNamesLanguage: true
    readonly property bool showGreetingLanguage: greetingNamesLanguage && greeting !== null
        && greetingLang === "" && String(greeting.key).indexOf("en") !== 0

    function startEdit() {
        peopleField.text = Model.peopleText(people)
        peopleField.forceActiveFocus()
    }

    onEditingPeopleChanged: if (editingPeople) Qt.callLater(startEdit)

    height: column.implicitHeight + Theme.spacingM * 2
    radius: Theme.cornerRadius
    color: Theme.cardSurface
    border.width: focused ? 1 : 0
    border.color: Theme.primary
    z: dragging ? 5 : 0
    scale: dragging ? 1.02 : 1
    opacity: dragging ? 0.92 : 1
    transform: Translate { y: card.shiftY }

    Behavior on scale { NumberAnimation { duration: 120 } }
    Behavior on shiftY {
        enabled: card.animateShift && !card.dragging
        NumberAnimation { duration: 140 }
    }

    HoverHandler { id: hover }

    TapHandler {
        onTapped: card.tapped()
    }

    Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spacingM
        spacing: Theme.spacingXS

        Item {
            width: parent.width
            height: Math.max(nameColumn.implicitHeight, timeRow.implicitHeight)

            Row {
                id: nameRow
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingXS

                // Grab to reorder.
                Item {
                    visible: !card.r.isLocal && card.hovered
                    width: visible ? 16 : 0
                    height: nameColumn.implicitHeight
                    anchors.verticalCenter: parent.verticalCenter

                    DIcon {
                        anchors.centerIn: parent
                        name: "drag_indicator"
                        size: Theme.iconSizeSmall
                        color: Theme.onSurfaceVariant
                    }

                    MouseArea {
                        id: grab
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        preventStealing: true
                        property real pressY: 0

                        function pointerY(mouse) { return grab.mapToItem(card.parent, 0, mouse.y).y }

                        onPressed: function(mouse) {
                            pressY = pointerY(mouse)
                            card.dragStarted()
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed) card.dragMoved(pointerY(mouse) - pressY)
                        }
                        onReleased: card.dragEnded()
                        onCanceled: card.dragEnded()
                    }
                }

                Column {
                    id: nameColumn

                    StyledText {
                        text: card.r.label || ""
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Medium
                        color: Theme.surfaceText
                    }

                    StyledText {
                        visible: !card.omarchy
                        text: {
                            if (card.r.isLocal) return "Here"
                            var bits = [card.r.relative, card.r.dayLabel, card.r.abbr]
                            return bits.filter(function(b) { return b }).join(" - ")
                        }
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.onSurfaceVariant
                    }
                }
            }

            Row {
                id: timeRow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingS

                // Hover actions.
                Rectangle {
                    visible: card.hovered && !card.editingPeople
                    anchors.verticalCenter: parent.verticalCenter
                    width: actionRow.implicitWidth + Theme.spacingXS * 2
                    height: 28
                    radius: height / 2
                    color: Theme.chipSurface

                    Row {
                        id: actionRow
                        anchors.centerIn: parent

                        Item {
                            visible: card.r.isLocal
                            width: visible ? 24 : 0
                            height: 24
                            DIcon {
                                anchors.centerIn: parent
                                name: "edit_location_alt"
                                size: Theme.iconSizeSmall
                                color: Theme.surfaceText
                            }
                            StateLayer {
                                anchors.fill: parent
                                onClicked: card.setHereRequested()
                            }
                        }

                        Item {
                            visible: !card.r.isLocal
                            width: visible ? 24 : 0
                            height: 24
                            DIcon {
                                anchors.centerIn: parent
                                name: card.people.length > 0 ? "group" : "group_add"
                                size: Theme.iconSizeSmall
                                color: Theme.surfaceText
                            }
                            StateLayer {
                                anchors.fill: parent
                                onClicked: card.editPeopleRequested()
                            }
                        }

                        Item {
                            visible: card.canMoveUp
                            width: visible ? 24 : 0
                            height: 24
                            DIcon {
                                anchors.centerIn: parent
                                name: "keyboard_arrow_up"
                                size: Theme.iconSizeSmall
                                color: Theme.surfaceText
                            }
                            StateLayer {
                                anchors.fill: parent
                                onClicked: card.moveUpRequested()
                            }
                        }

                        Item {
                            visible: card.canRemove
                            width: visible ? 24 : 0
                            height: 24
                            DIcon {
                                anchors.centerIn: parent
                                name: "close"
                                size: Theme.iconSizeSmall
                                color: Theme.surfaceText
                            }
                            StateLayer {
                                anchors.fill: parent
                                onClicked: card.removeRequested()
                            }
                        }
                    }
                }

                DIcon {
                    visible: !card.omarchy && card.r.kind !== undefined && card.r.kind !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    name: card.weatherIcon
                    size: Theme.iconSizeSmall
                    color: Theme.onSurfaceVariant
                }

                StyledText {
                    visible: text !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.r.temp || ""
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.onSurfaceVariant
                }

                DIcon {
                    visible: card.omarchy && card.r.kind !== undefined && card.r.kind !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    name: card.weatherIcon
                    size: Theme.iconSizeSmall
                    color: Theme.onSurfaceVariant
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.r.ready ? card.r.time : "--:--"
                        font.pixelSize: Theme.fontSizeXLarge
                        font.weight: Font.Medium
                        color: Theme.surfaceText
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        text: card.r.meridiem || ""
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.onSurfaceVariant
                    }
                }
            }
        }

        // Who is here: faces, then names.
        Row {
            visible: card.people.length > 0 && !card.editingPeople
            width: parent.width
            spacing: Theme.spacingS

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: -6

                Repeater {
                    model: card.people.slice(0, 4)

                    EwAvatar {
                        required property var modelData
                        name: Model.personName(modelData, card.profiles)
                        source: {
                            var p = card.profiles[Model.personHandle(modelData)]
                            return p ? p.avatar : ""
                        }
                        stamp: card.profileStamp
                        size: 20
                        ground: card.color
                    }
                }
            }

            StyledText {
                id: peopleNames
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 4 * 14 - Theme.spacingS * 2
                text: card.people.map(function(p) { return Model.personName(p, card.profiles) }).join(", ")
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.onSurfaceVariant
                elide: Text.ElideRight
            }
        }

        DTextField {
            id: peopleField
            visible: card.editingPeople
            width: parent.width
            placeholderText: "Names, or @github handles, separated by commas"
            onAccepted: card.peopleCommitted(text)
            onEditingFinished: if (card.editingPeople) card.peopleCommitted(text)
            Keys.onEscapePressed: card.peopleCancelled()
        }

        // The date, and the greeting in its place while hovered.
        Item {
            width: parent.width
            height: dateLine.implicitHeight
            visible: card.r.ready === true

            readonly property bool greet: card.hovered && card.greeting !== null

            // Omarchy layout: the zone and its offset sit at the right of this line.
            StyledText {
                id: zoneText
                visible: card.omarchy
                anchors.right: parent.right
                text: card.r.isLocal ? (card.r.abbr || "")
                    : [card.r.abbr, card.r.relative].filter(function(b) { return b }).join("  ")
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.onSurfaceVariant
            }

            StyledText {
                id: dateLine
                anchors.left: parent.left
                width: parent.width - (card.omarchy ? zoneText.implicitWidth + Theme.spacingM : 0)
                elide: Text.ElideRight
                text: card.omarchy && card.r.dayLabel ? (card.r.date || "") + "  \u00b7  " + card.r.dayLabel
                                                      : (card.r.date || "")
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.onSurfaceVariant
                opacity: parent.greet ? 0 : 1
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 110 } }
            }

            StyledText {
                anchors.left: parent.left
                width: parent.width - (card.omarchy ? zoneText.implicitWidth + Theme.spacingM : 0)
                text: card.greeting
                    ? card.greeting.text + (card.greeting.roman ? "  (" + card.greeting.roman + ")" : "")
                      + (card.showGreetingLanguage ? "  -  " + card.greeting.language : "")
                    : ""
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.onSurfaceVariant
                elide: Text.ElideRight
                opacity: parent.greet ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 110 } }
            }
        }

        EwStrip {
            width: parent.width
            visible: card.r.ready === true
            ready: card.r.ready === true
            offsetMinutes: card.r.offsetMinutes || 0
            progress: card.r.progress || 0
            fallbackLit: card.r.lit === true
            hasPlace: card.r.place !== null && card.r.place !== undefined
            lat: hasPlace ? card.r.place.lat : 0
            lon: hasPlace ? card.r.place.lon : 0
            nowMs: card.nowMs
            hovered: card.hovered
            hour24: card.hour24
            moonPhase: card.moonPhase
            onScrubStarted: function(f) { card.scrubStarted(f) }
            onScrubMoved: function(f) { card.scrubMoved(f) }
            onScrubEnded: card.scrubEnded()
            onMoonShowRequested: card.moonShowRequested()
        }
    }
}
