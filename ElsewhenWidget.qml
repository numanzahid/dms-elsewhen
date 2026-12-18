import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Services
import "Model.js" as Model
import "ElsewhenSolar.js" as Solar
import "ui"
import "ui/EwPeople.js" as People
import "ui/Greetings.js" as Greet

// World clock for the DankBar. The time and city logic is Model.js and
// ElsewhenSun/ElsewhenSolar.js from Omarchy's Elsewhen plugin (see NOTICE);
// this file and ui/ are the DMS front end.
PluginComponent {
    id: root

    layerNamespacePlugin: "elsewhen"

    // ---- settings

    // Popout settings.
    readonly property bool hour24: Model.resolveHour24(pluginData.timeFormat || "auto", SettingsData.use24HourClock)
    readonly property bool showWeather: pluginData.showWeather !== false
    readonly property string units: Model.resolveUnits(
        pluginData.units === "auto" ? "" : pluginData.units, SettingsData.useFahrenheit ? "F" : "C")
    readonly property string offsetMode: pluginData.offsetMode === "utc" ? "utc" : "home"

    // barStyle was one setting for both the bar and the popout (version 1.1).
    readonly property bool legacyCities: pluginData.barStyle === "cities"

    // The popout follows Omarchy's layout, or the original card layout.
    readonly property bool omarchy: pluginData.popupLayout !== undefined
        ? pluginData.popupLayout !== "original" : !legacyCities

    // Bar settings: an optional clock, an optional weather icon next to the globe,
    // and the first few cities, each with its own time format.
    readonly property bool showClock: pluginData.showClock !== undefined
        ? pluginData.showClock !== false : !legacyCities
    readonly property bool barShowWeather: pluginData.barShowWeather !== false
    readonly property bool iconsLeft: pluginData.iconSide === "left"
    readonly property bool barHour24: {
        var f = pluginData.barTimeFormat
        return (f === undefined || f === "same") ? hour24 : Model.resolveHour24(f, SettingsData.use24HourClock)
    }
    readonly property int pillCities: {
        var raw = pluginData.pillCities !== undefined ? pluginData.pillCities : (legacyCities ? 2 : 0)
        var n = parseInt(String(raw))
        return isNaN(n) ? 0 : Math.max(0, Math.min(6, n))
    }

    // Weather is fetched when either the popout or the bar icon uses it.
    readonly property bool weatherWanted: showWeather || barShowWeather

    // Greeting language on hover: the city's own, your system's, or English.
    readonly property string greetingLang: {
        var m = pluginData.greetingLanguage
        if (m === "english") return "en"
        if (m === "system") return Greet.keyForLocale(Qt.locale().name)
        return ""
    }

    readonly property bool greetingEnabled: pluginData.showGreeting !== false
    readonly property bool greetingNamesLanguage: pluginData.greetingShowLanguage !== false

    function setSetting(key, value) {
        if (pluginService) pluginService.savePluginData(pluginId, key, value)
    }

    // ---- state

    property var zones: []
    property var probe: ({})
    property string localZone: ""
    property double nowMs: Date.now()
    property var coords: ({})
    property var weather: ({})
    property var geoFailed: ({})
    property string zoneOptText: ""

    property string searchText: ""
    property string searchMode: "add"
    property var placeResults: []
    property var searchResults: []
    property string activeQuery: ""
    property bool placePending: false
    property bool probePending: false

    property bool globeMode: false
    property int focusRow: -1

    readonly property var zoneOptList: Model.zoneOptions(zoneOptText, [])
    readonly property int localOffset: probe[localZone] ? probe[localZone].offsetMinutes : -new Date().getTimezoneOffset()

    // Where you are: the system zone's city, or a place you picked while the machine stays on that zone.
    readonly property var hereInfo: {
        var h = pluginData.here
        return (h && h.zone === localZone && h.name) ? h : null
    }
    readonly property string homeLabel: hereInfo ? hereInfo.name : Model.labelForZoneId(localZone)
    readonly property var homeZoneObj: {
        var o = { label: homeLabel, id: localZone }
        if (hereInfo && hereInfo.lat !== undefined) {
            o.lat = hereInfo.lat
            o.lon = hereInfo.lon
        }
        return o
    }
    readonly property var allZones: localZone !== "" ? [homeZoneObj].concat(zones) : zones

    // ---- time shifting (scrubbing) and the moon

    property real scrubMinutes: 0
    readonly property double effectiveMs: nowMs + scrubMinutes * 60000
    readonly property string scrubLabel: Model.formatScrubDelta(scrubMinutes, null)

    function scrubTo(row, fraction) {
        if (!row || !row.ready) return
        var parts = Model.zoneParts(nowMs, row.offsetMinutes)
        scrubMinutes = Model.scrubDeltaMinutes(fraction, parts.hour * 60 + parts.minute)
    }

    function beginScrub(row, fraction) {
        scrubHold.stop()
        scrubTo(row, fraction)
    }

    function endScrub() { scrubHold.restart() }

    function shiftHour(step) {
        scrubHold.stop()
        scrubMinutes = Math.round(scrubMinutes) + step * 60
    }

    function resetScrub() {
        scrubHold.stop()
        scrubMinutes = 0
    }

    // Held a few seconds after you let go, then back to now.
    Timer {
        id: scrubHold
        interval: 6000
        onTriggered: root.scrubMinutes = 0
    }

    property bool moonShowing: false
    property real moonDemo: -1
    readonly property var moonShowStops: [0, 0.12, 0.25, 0.38, 0.5, 0.62, 0.75, 0.88, 1]
    property int moonShowStep: 0
    readonly property real moonPhase: moonShowing && moonDemo >= 0 ? moonDemo : Solar.moonPhase(effectiveMs)

    function startMoonShow() {
        moonShowStep = 0
        moonShowing = true
        moonDemo = moonShowStops[0]
        moonShowTimer.restart()
    }

    Timer {
        id: moonShowTimer
        interval: 450
        repeat: true
        onTriggered: {
            root.moonShowStep++
            if (root.moonShowStep >= root.moonShowStops.length) {
                stop()
                root.moonShowing = false
                root.moonDemo = -1
                return
            }
            root.moonDemo = root.moonShowStops[root.moonShowStep]
        }
    }

    // ---- rows

    readonly property var clockRows: {
        var list = allZones
        var base = Model.rows(list, probe, effectiveMs, localOffset, hour24, null)
        var keys = Model.rowKeys(list)
        var shift = list.length - zones.length
        for (var i = 0; i < base.length; i++) {
            var z = list[i]
            var k = keys[i]
            var b = base[i]
            b.isLocal = i < shift
            b.zoneIndex = i - shift
            b.key = k
            b.place = coords[k] || (z.lat !== undefined ? { lat: z.lat, lon: z.lon } : null)
            b.temp = ""
            b.kind = ""
            var w = showWeather ? weather[k] : null
            if (w) {
                b.temp = Model.formatTemp(w.c, units, null)
                b.kind = Model.weatherKind(w.w)
            }
            if (offsetMode === "utc" && b.ready) b.relative = Model.utcOffsetLabel(b.offsetMinutes, null)
        }
        return base
    }

    readonly property string localTimeText: Model.formatClock(nowMs, localOffset, hour24, null)

    function abbr(label) {
        var words = String(label).split(/\s+/).filter(function(w) { return w !== "" })
        if (words.length > 1)
            return words.map(function(w) { return w.charAt(0) }).join("").toUpperCase().slice(0, 3)
        return String(label).slice(0, 3).toUpperCase()
    }

    readonly property string pillClock: {
        var parts = Model.zoneParts(nowMs, localOffset)
        var t = Model.formatTime(parts, barHour24, null)
        if (!barHour24) t += " " + Model.meridiem(parts, null)
        return Qt.formatDateTime(new Date(nowMs), "dddd") + " " + t
    }

    // The weather of the home city, for the bar icon.
    readonly property string homeWeatherIcon: {
        if (!barShowWeather || localZone === "") return ""
        var w = weather[Model.rowKeys(allZones)[0]]
        if (!w) return ""
        return ({ sunny: "wb_sunny", partly: "partly_cloudy_day", cloudy: "cloud",
                  rain: "rainy", snow: "ac_unit" })[Model.weatherKind(w.w)] || "cloud"
    }

    // The bar always shows the live time, even while the popout is scrubbed.
    readonly property string pillText: {
        var out = []
        for (var i = 0; i < zones.length && out.length < pillCities; i++) {
            var info = probe[zones[i].id]
            if (!info) continue
            var parts = Model.zoneParts(nowMs, info.offsetMinutes)
            out.push(abbr(zones[i].label) + " " + Model.formatTime(parts, barHour24, null)
                     + (barHour24 ? "" : Model.meridiem(parts, null).charAt(0).toLowerCase()))
        }
        return out.join("  ")
    }

    // ---- cities

    function loadZones() {
        var parsed = Model.parseCities(pluginData.cities, "")
        if (parsed.length === 0) parsed = Model.parseZones(Model.DEFAULT_ZONES)
        if (JSON.stringify(parsed) !== JSON.stringify(zones)) zones = parsed
    }

    function saveZones(list) {
        zones = list
        setSetting("cities", Model.serializeCities(list))
    }

    function addCity(option) {
        var next = Model.addZone(zones, option.value, option.label, option)
        if (next !== zones) saveZones(next)
    }

    function setPeople(zoneIndex, text) {
        saveZones(Model.setPeopleAt(zones, zoneIndex, Model.parsePeople(text)))
    }

    function chooseHere(option) {
        var h = { name: option.label, zone: localZone }
        if (option.lat !== undefined) {
            h.lat = option.lat
            h.lon = option.lon
        }
        setSetting("here", h)
    }

    onPluginDataChanged: loadZones()
    onZonesChanged: {
        runProbe()
        weatherRetry.restart()
        fetchProfiles()
    }
    // Deferred so allZones has caught up with the change first.
    onHomeZoneObjChanged: weatherRetry.restart()

    Component.onCompleted: {
        loadZones()
        tzProc.running = true
        runProbe()
        refreshWeather()
        fetchProfiles()
    }

    // ---- first run: a spread of cities around the clock from where you are

    property bool seedChecked: false

    Timer {
        interval: 1500
        running: true
        onTriggered: root.maybeSeed()
    }

    function maybeSeed() {
        if (seedChecked) return
        seedChecked = true
        if (pluginData.cities !== undefined || pluginData.seeded === true) return
        seedProc.command = Model.probeCommand(Model.seedCandidateZones(), true)
        seedProc.running = true
    }

    function finishSeed(text) {
        var lz = Model.localZoneFromProbe(text)
        var map = Model.parseProbe(text)
        var offs = {}
        for (var id in map) offs[id] = map[id].offsetMinutes
        var seeded = []
        if (lz !== "" && offs[lz] !== undefined)
            seeded = Model.seedZones({ label: Model.labelForZoneId(lz), id: lz }, offs, 4).slice(1)
        if (seeded.length > 0) {
            saveZones(seeded)
            setSetting("seeded", true)
        }
    }

    Process {
        id: seedProc
        stdout: StdioCollector {
            onStreamFinished: root.finishSeed(text)
        }
    }

    // ---- clock

    Timer {
        interval: root.interactionActive ? 1000 : 5000
        running: true
        repeat: true
        onTriggered: root.nowMs = Date.now()
    }

    // UTC offsets change with daylight saving, so they are read again now and then.
    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        onTriggered: root.runProbe()
    }

    function uniqueIds() {
        var seen = {}
        var out = []
        for (var i = 0; i < zones.length; i++) {
            if (!seen[zones[i].id]) {
                seen[zones[i].id] = true
                out.push(zones[i].id)
            }
        }
        return out
    }

    function runProbe() {
        if (probeProc.running) {
            probePending = true
            return
        }
        probeProc.command = Model.probeCommand(uniqueIds(), true)
        probeProc.running = true
    }

    function handleProbe(text) {
        var lz = Model.localZoneFromProbe(text)
        if (lz !== "") localZone = lz
        probe = Model.parseProbe(text)
    }

    Process {
        id: probeProc
        stdout: StdioCollector {
            onStreamFinished: root.handleProbe(text)
        }
        onExited: {
            if (root.probePending) {
                root.probePending = false
                root.runProbe()
            }
        }
    }

    Process {
        id: tzProc
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector {
            onStreamFinished: root.zoneOptText = text
        }
    }

    // ---- weather (Open-Meteo)

    property var geoQueue: []
    property var forecastKeys: []
    property var forecastPoints: []

    Timer {
        interval: Model.WEATHER_TTL_MS
        running: root.weatherWanted
        repeat: true
        onTriggered: root.refreshWeather()
    }

    onWeatherWantedChanged: if (weatherWanted) refreshWeather()

    // A request that arrives while one is running is retried shortly, not dropped.
    Timer {
        id: weatherRetry
        interval: 1500
        onTriggered: root.refreshWeather()
    }

    function refreshWeather() {
        if (!weatherWanted || localZone === "") return
        if (geoProc.running || forecastProc.running) {
            weatherRetry.restart()
            return
        }
        var list = allZones
        var keys = Model.rowKeys(list)
        var c = Object.assign({}, coords)
        var need = []
        for (var i = 0; i < list.length; i++) {
            var z = list[i]
            if (z.id === "" || z.label === "") continue
            if (z.lat !== undefined) c[keys[i]] = { lat: z.lat, lon: z.lon }
            else if (!c[keys[i]] && !geoFailed[keys[i]]) need.push({ key: keys[i], zone: z })
        }
        coords = c
        geoQueue = need
        nextGeocode()
    }

    property var geoTarget: null
    property bool geoGot: false
    property bool geoExited: false

    function nextGeocode() {
        if (geoProc.running) return
        if (geoQueue.length === 0) {
            fetchForecast()
            return
        }
        geoTarget = geoQueue[0]
        geoQueue = geoQueue.slice(1)
        geoGot = false
        geoExited = false
        geoProc.command = ["dms", "dl", "--timeout", "8", Model.geocodeUrl(geoTarget.zone.label)]
        geoProc.running = true
    }

    function handleGeocode(text) {
        var target = geoTarget
        if (target) {
            var r = Model.pickGeocode(text, target.zone.id)
            if (r.place) {
                var c = Object.assign({}, coords)
                c[target.key] = r.place
                coords = c
            } else {
                var f = Object.assign({}, geoFailed)
                f[target.key] = true
                geoFailed = f
            }
        }
        geoGot = true
        geoAdvance()
    }

    // The next lookup starts once this one has both delivered its output and exited.
    function geoAdvance() {
        if (geoGot && geoExited) nextGeocode()
    }

    function fetchForecast() {
        var keys = Model.rowKeys(allZones)
        var ks = []
        var pts = []
        for (var i = 0; i < keys.length; i++) {
            var p = coords[keys[i]]
            if (p && Model.weatherStale(weather[keys[i]], Date.now(), p)) {
                ks.push(keys[i])
                pts.push(p)
            }
        }
        if (ks.length === 0) return
        forecastKeys = ks
        forecastPoints = pts
        forecastProc.command = ["dms", "dl", "--timeout", "8", Model.forecastUrl(pts)]
        forecastProc.running = true
    }

    Process {
        id: geoProc
        stdout: StdioCollector {
            onStreamFinished: root.handleGeocode(text)
        }
        // The next lookup waits for this process to exit; starting it earlier is ignored.
        onExited: {
            root.geoExited = true
            root.geoAdvance()
        }
    }

    Process {
        id: forecastProc
        stdout: StdioCollector {
            onStreamFinished: root.weather = Object.assign({}, root.weather,
                Model.parseForecast(text, root.forecastKeys, Date.now(), root.forecastPoints))
        }
    }

    // ---- people: GitHub profiles for @handles, cached for a week

    property var profiles: ({})
    property var profilesTried: ({})
    property double profileStamp: 0
    property bool profilesQueued: false

    function fetchProfiles() {
        var wanted = Model.handlesIn(zones).filter(function(h) { return !profilesTried[h] })
        if (wanted.length === 0) return
        if (peopleProc.running) {
            profilesQueued = true
            return
        }
        var tried = Object.assign({}, profilesTried)
        wanted.forEach(function(h) { tried[h] = true })
        profilesTried = tried
        peopleProc.command = People.profilesCommand(wanted)
        peopleProc.running = true
    }

    Process {
        id: peopleProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.profiles = Object.assign({}, root.profiles, Model.parseProfiles(text))
                root.profileStamp = Date.now()
            }
        }
        onExited: {
            if (root.profilesQueued) {
                root.profilesQueued = false
                root.fetchProfiles()
            }
        }
    }

    // ---- globe data

    property bool globeLoaded: false
    property var land: []
    property var builtIn: []
    property var globeOffsets: ({})

    readonly property string pluginPath: String(Qt.resolvedUrl(".")).replace("file://", "")

    FileView {
        path: root.globeLoaded ? root.pluginPath + "world.json" : ""
        onLoaded: {
            try { root.land = JSON.parse(text()) } catch (e) { }
        }
    }

    FileView {
        path: root.globeLoaded ? root.pluginPath + "cities.json" : ""
        onLoaded: {
            try {
                root.builtIn = JSON.parse(text())
                root.probeGlobeZones()
            } catch (e) { }
        }
    }

    function probeGlobeZones() {
        if (globeProc.running || builtIn.length === 0) return
        var seen = {}
        var ids = []
        for (var i = 0; i < builtIn.length; i++) {
            if (!seen[builtIn[i][1]]) {
                seen[builtIn[i][1]] = true
                ids.push(builtIn[i][1])
            }
        }
        globeProc.command = Model.probeCommand(ids, false)
        globeProc.running = true
    }

    Process {
        id: globeProc
        stdout: StdioCollector {
            onStreamFinished: {
                var map = Model.parseProbe(text)
                var offs = {}
                for (var id in map) offs[id] = map[id].offsetMinutes
                root.globeOffsets = offs
            }
        }
    }

    function openGlobe() {
        globeLoaded = true
        globeMode = true
    }

    // Offsets for everything the globe can show: its own probe plus the rows'.
    readonly property var allOffsets: {
        var o = Object.assign({}, globeOffsets)
        for (var id in probe) o[id] = probe[id].offsetMinutes
        return o
    }

    // [name, zone, lat, lon, rank] for the cities you track, where coordinates are known.
    readonly property var trackedForGlobe: {
        var out = []
        var keys = Model.rowKeys(zones)
        for (var i = 0; i < zones.length; i++) {
            var z = zones[i]
            var p = coords[keys[i]] || (z.lat !== undefined ? { lat: z.lat, lon: z.lon } : null)
            if (p) out.push([z.label, z.id, p.lat, p.lon, 1])
        }
        return out
    }

    readonly property var homeRowForGlobe: {
        if (localZone === "") return []
        var keys = Model.rowKeys(allZones)
        var p = coords[keys[0]] || (homeZoneObj.lat !== undefined ? { lat: homeZoneObj.lat, lon: homeZoneObj.lon } : null)
        return p ? [homeLabel, localZone, p.lat, p.lon, 1] : []
    }

    // ---- city search

    function startSearch(mode) {
        searchMode = mode
    }

    function setQuery(text) {
        searchText = text
        if (text.trim() === "") {
            placeResults = []
            searchResults = []
            return
        }
        updateSearchResults()
        searchDebounce.restart()
    }

    function updateSearchResults() {
        var offline = Model.searchZones(zoneOptList, searchText, 6)
        searchResults = Model.mergePlaces(offline, placeResults, searchMode === "add" ? zones : [], 8)
    }

    function pickResult(option) {
        if (searchMode === "home") chooseHere(option)
        else addCity(option)
        searchMode = "add"
    }

    Timer {
        id: searchDebounce
        interval: 400
        onTriggered: root.runPlaceSearch()
    }

    function runPlaceSearch() {
        var q = Model.placeQuery(searchText)
        if (q === "") {
            placeResults = []
            updateSearchResults()
            return
        }
        if (placeProc.running) {
            placePending = true
            return
        }
        activeQuery = q
        placeProc.command = ["dms", "dl", "--timeout", "8", Model.geocodeUrl(q)]
        placeProc.running = true
    }

    function handlePlaces(text) {
        if (Model.placeQuery(searchText) !== activeQuery) return
        placeResults = Model.placeOptions(text)
        updateSearchResults()
    }

    Process {
        id: placeProc
        stdout: StdioCollector {
            onStreamFinished: root.handlePlaces(text)
        }
        onExited: {
            if (root.placePending) {
                root.placePending = false
                root.runPlaceSearch()
            }
        }
    }

    // ---- bar

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingS
            layoutDirection: root.iconsLeft ? Qt.RightToLeft : Qt.LeftToRight

            // The clock and the cities you chose.
            Row {
                visible: root.showClock || root.pillText !== ""
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingS

                StyledText {
                    visible: root.showClock
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.pillClock
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.surfaceText
                }

                StyledText {
                    visible: text !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.pillText
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.surfaceText
                }
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingXS

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "public"
                    size: Theme.iconSizeSmall
                    color: Theme.surfaceText
                }

                DIcon {
                    visible: root.homeWeatherIcon !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.homeWeatherIcon
                    size: Theme.iconSizeSmall
                    color: Theme.surfaceText
                }
            }
        }
    }

    verticalBarPill: Component {
        DIcon {
            name: "public"
            size: Theme.iconSizeSmall
            color: Theme.surfaceText
        }
    }

    // ---- popout

    popoutWidth: 400

    popoutContent: Component {
        PopoutComponent {
            id: popout

            headerText: ""

            Column {
                id: content
                width: parent.width
                spacing: Theme.spacingS
                focus: true

                Component.onCompleted: Qt.callLater(function() { content.forceActiveFocus() })

                // ---- keyboard

                function focusedRow() { return root.clockRows[root.focusRow] || null }

                // Omarchy style keeps "+ Add a city" as a button until it is used.
                property bool addOpen: false
                readonly property bool fieldShown: !root.omarchy || addOpen || root.searchMode === "home"

                function openAdd() {
                    addOpen = true
                    Qt.callLater(function() { searchField.forceActiveFocus() })
                }

                function closeAdd() {
                    addOpen = false
                    searchField.text = ""
                    root.searchMode = "add"
                    content.forceActiveFocus()
                }

                Keys.onPressed: function(event) {
                    var n = root.clockRows.length
                    var shift = (event.modifiers & Qt.ShiftModifier) !== 0
                    var row = focusedRow()
                    if (event.key === Qt.Key_Escape) {
                        if (root.scrubMinutes !== 0) { root.resetScrub(); event.accepted = true }
                        else if (root.globeMode) { root.globeMode = false; event.accepted = true }
                    } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                        var step = event.key === Qt.Key_Down ? 1 : -1
                        if (shift && row && !row.isLocal) {
                            var to = row.zoneIndex + step
                            if (to >= 0 && to < root.zones.length) {
                                root.saveZones(Model.moveZone(root.zones, row.zoneIndex, to))
                                root.focusRow += step
                            }
                        } else if (!root.globeMode) {
                            root.focusRow = Model.moveSelection(root.focusRow < 0 ? (step > 0 ? -1 : 0) : root.focusRow, step, n)
                        }
                        event.accepted = true
                    } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                        if (row && !row.isLocal && root.zones.length > 1) {
                            root.saveZones(Model.removeZoneAt(root.zones, row.zoneIndex))
                            root.focusRow = Math.min(root.focusRow, root.clockRows.length - 1)
                        }
                        event.accepted = true
                    } else if (event.key === Qt.Key_BracketLeft) {
                        root.shiftHour(-1)
                        event.accepted = true
                    } else if (event.key === Qt.Key_BracketRight) {
                        root.shiftHour(1)
                        event.accepted = true
                    } else if (event.key === Qt.Key_G) {
                        if (root.globeMode) root.globeMode = false
                        else root.openGlobe()
                        event.accepted = true
                    } else if (event.key === Qt.Key_P) {
                        if (row && !row.isLocal) listArea.editIndex = row.zoneIndex
                        event.accepted = true
                    } else if (event.key === Qt.Key_Slash) {
                        content.openAdd()
                        event.accepted = true
                    }
                }

                // ---- header: the mini globe opens the big one

                // ---- Omarchy header: a line, then World (globe) Clock, centered.
                // The line gives way to the setting chips while the header is hovered.

                Item {
                    id: omarchyHeader
                    visible: root.omarchy
                    width: parent.width
                    height: omarchyHeaderColumn.implicitHeight + Theme.spacingXS

                    HoverHandler { id: omarchyHeaderHover }

                    Column {
                        id: omarchyHeaderColumn
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.spacingXS

                        Item {
                            width: omarchyHeader.width
                            height: 26

                            readonly property bool chips: omarchyHeaderHover.hovered || root.scrubMinutes !== 0

                            EwArcText {
                                anchors.centerIn: parent
                                width: parent.width
                                text: root.localZone !== ""
                                    ? "It's " + root.localTimeText + " here in " + root.homeLabel : ""
                                pixelSize: Theme.fontSizeSmall
                                rise: 6
                                color: Theme.onSurfaceVariant
                                opacity: parent.chips ? 0 : 1
                                visible: opacity > 0
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: Theme.spacingXS
                                opacity: parent.chips ? 1 : 0
                                visible: opacity > 0
                                Behavior on opacity { NumberAnimation { duration: 120 } }

                                EwChip {
                                    visible: root.scrubMinutes !== 0
                                    accent: true
                                    label: root.scrubLabel + "  reset"
                                    onClicked: root.resetScrub()
                                }

                                EwChip {
                                    label: root.hour24 ? "24h" : "12h"
                                    onClicked: root.setSetting("timeFormat", root.hour24 ? "12" : "24")
                                }

                                EwChip {
                                    visible: root.showWeather
                                    label: root.units === "C" ? "C" : "F"
                                    onClicked: root.setSetting("units", root.units === "C" ? "F" : "C")
                                }

                                EwChip {
                                    label: root.offsetMode === "utc" ? "UTC" : "from me"
                                    onClicked: root.setSetting("offsetMode", root.offsetMode === "utc" ? "home" : "utc")
                                }
                            }
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: Theme.spacingM

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "World"
                                font.pixelSize: Theme.fontSizeLarge
                                font.letterSpacing: 1
                                color: Theme.surfaceText
                            }

                            EwMiniGlobe {
                                id: omarchyGlobe
                                width: 34
                                height: 34
                                anchors.verticalCenter: parent.verticalCenter
                                land: root.land
                                ocean: Theme.cardSurface
                                spin: miniGlobe.spin
                                showMarker: miniGlobe.showMarker
                                markerLat: miniGlobe.markerLat
                                markerLon: miniGlobe.markerLon

                                StateLayer {
                                    anchors.fill: parent
                                    cornerRadius: width / 2
                                    onClicked: root.globeMode ? root.globeMode = false : root.openGlobe()
                                }
                            }

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Clock"
                                font.pixelSize: Theme.fontSizeLarge
                                font.letterSpacing: 1
                                color: Theme.surfaceText
                            }
                        }
                    }
                }

                Item {
                    visible: !root.omarchy
                    width: parent.width
                    height: 34

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.spacingS

                        EwMiniGlobe {
                            id: miniGlobe
                            width: 28
                            height: 28
                            anchors.verticalCenter: parent.verticalCenter
                            land: root.land
                            ocean: Theme.cardSurface
                            spin: root.hereInfo && root.hereInfo.lon !== undefined ? root.hereInfo.lon : root.localOffset * 0.25
                            showMarker: root.hereInfo !== null && root.hereInfo.lat !== undefined
                            markerLat: root.hereInfo && root.hereInfo.lat !== undefined ? root.hereInfo.lat : 0
                            markerLon: root.hereInfo && root.hereInfo.lon !== undefined ? root.hereInfo.lon : 0

                            Component.onCompleted: root.globeLoaded = true

                            StateLayer {
                                anchors.fill: parent
                                cornerRadius: width / 2
                                onClicked: root.globeMode ? root.globeMode = false : root.openGlobe()
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                text: root.globeMode ? "Globe" : "World clock"
                                font.pixelSize: Theme.fontSizeLarge
                                font.weight: Font.Medium
                                color: Theme.surfaceText
                            }

                            StyledText {
                                text: root.localZone !== "" ? root.homeLabel + " - " + root.localTimeText : ""
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.onSurfaceVariant
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.spacingXS

                        EwChip {
                            visible: root.scrubMinutes !== 0
                            accent: true
                            label: root.scrubLabel + "  reset"
                            onClicked: root.resetScrub()
                        }

                        EwChip {
                            label: root.hour24 ? "24h" : "12h"
                            onClicked: root.setSetting("timeFormat", root.hour24 ? "12" : "24")
                        }

                        EwChip {
                            visible: root.showWeather
                            label: root.units === "C" ? "C" : "F"
                            onClicked: root.setSetting("units", root.units === "C" ? "F" : "C")
                        }

                        EwChip {
                            label: root.offsetMode === "utc" ? "UTC" : "from me"
                            onClicked: root.setSetting("offsetMode", root.offsetMode === "utc" ? "home" : "utc")
                        }
                    }
                }

                // ---- the globe and the list share one stage. The popout window is
                // sized from its content, so the stage height never animates (that
                // resizes the window every frame): the panes crossfade, and the
                // height changes once at each end.

                // 0 = list, 1 = globe.
                property real globeReveal: root.globeMode ? 1 : 0
                Behavior on globeReveal {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                Item {
                    id: stage
                    width: parent.width
                    height: (content.globeReveal !== (root.globeMode ? 1 : 0))
                        ? Math.max(globeView.height, listArea.height)
                        : (root.globeMode ? globeView.height : listArea.height)

                EwGlobe {
                    id: globeView
                    visible: content.globeReveal > 0
                    anchors.top: parent.top
                    width: parent.width
                    height: implicitHeight
                    opacity: content.globeReveal
                    land: root.land
                    builtIn: root.builtIn
                    tracked: root.trackedForGlobe
                    homeRow: root.homeRowForGlobe
                    offsets: root.allOffsets
                    nowMs: root.effectiveMs
                    hour24: root.hour24
                    offsetMode: root.offsetMode
                    homeOffsetMinutes: root.localOffset
                    moonPhase: root.moonPhase
                    onAddRequested: function(label, zone, lat, lon) {
                        root.addCity({ value: zone, label: label, lat: lat, lon: lon })
                    }
                    onOffsetModeToggleRequested: root.setSetting("offsetMode", root.offsetMode === "utc" ? "home" : "utc")
                    onVisibleChanged: if (visible) Qt.callLater(globeView.showFirst)
                }

                // ---- the list

                Flickable {
                    id: listArea
                    visible: content.globeReveal < 1
                    anchors.top: parent.top
                    width: parent.width
                    height: Math.min(cityColumn.implicitHeight, 460)
                    opacity: 1 - content.globeReveal
                    contentHeight: cityColumn.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    // Which city's people are being edited (zone index), or -1.
                    property int editIndex: -1

                    // Row drag: rows move by transform while dragging; the order lands on drop.
                    property int dragIndex: -1
                    property real dragOffset: 0
                    property real rowPitch: 0
                    property var rowPitches: []
                    property int dragTarget: -1
                    property bool landing: false

                    readonly property int shift: root.clockRows.length - root.zones.length

                    function beginDrag(rowIndex) {
                        var zi = rowIndex - shift
                        var item = cityRepeater.itemAt(rowIndex)
                        if (zi < 0 || !item) return
                        var pitch = item.height + cityColumn.spacing
                        var pitches = []
                        for (var i = 0; i < root.zones.length; i++) {
                            var it = cityRepeater.itemAt(i + shift)
                            pitches.push(it ? it.height + cityColumn.spacing : pitch)
                        }
                        dragIndex = zi
                        dragTarget = zi
                        rowPitch = pitch
                        rowPitches = pitches
                    }

                    function moveDrag(offset) {
                        if (dragIndex < 0) return
                        dragOffset = offset
                        dragTarget = Model.dragTargetFor(dragIndex, dragOffset, rowPitch, dragTarget, root.zones.length, rowPitches)
                    }

                    function endDrag() {
                        if (dragIndex < 0) return
                        var from = dragIndex
                        var to = dragTarget
                        landing = true
                        dragIndex = -1
                        dragTarget = -1
                        dragOffset = 0
                        if (to >= 0 && to !== from) root.saveZones(Model.moveZone(root.zones, from, to))
                        landing = false
                    }

                    Column {
                        id: cityColumn
                        width: listArea.width
                        spacing: Theme.spacingS

                        Repeater {
                            id: cityRepeater
                            model: root.clockRows.length

                            delegate: EwCityCard {
                                id: card

                                required property int index

                                width: cityColumn.width
                                r: root.clockRows[index] || ({})
                                hour24: root.hour24
                                nowMs: root.effectiveMs
                                moonPhase: root.moonPhase
                                greetingLang: root.greetingLang
                                greetingEnabled: root.greetingEnabled
                                greetingNamesLanguage: root.greetingNamesLanguage
                                omarchy: root.omarchy
                                profiles: root.profiles
                                profileStamp: root.profileStamp
                                focused: root.focusRow === index
                                canRemove: !r.isLocal && root.zones.length > 1
                                canMoveUp: !r.isLocal && r.zoneIndex > 0
                                editingPeople: !r.isLocal && listArea.editIndex === r.zoneIndex
                                dragging: !r.isLocal && listArea.dragIndex === r.zoneIndex
                                animateShift: !listArea.landing
                                shiftY: r.isLocal ? 0 : Model.rowShift(r.zoneIndex, listArea.dragIndex, listArea.dragTarget,
                                                                       listArea.dragOffset, listArea.rowPitch)

                                onTapped: root.focusRow = index
                                onRemoveRequested: root.saveZones(Model.removeZoneAt(root.zones, r.zoneIndex))
                                onMoveUpRequested: root.saveZones(Model.moveZone(root.zones, r.zoneIndex, r.zoneIndex - 1))
                                onEditPeopleRequested: listArea.editIndex = r.zoneIndex
                                onPeopleCommitted: function(text) {
                                    listArea.editIndex = -1
                                    root.setPeople(r.zoneIndex, text)
                                    content.forceActiveFocus()
                                }
                                onPeopleCancelled: {
                                    listArea.editIndex = -1
                                    content.forceActiveFocus()
                                }
                                onSetHereRequested: {
                                    root.startSearch("home")
                                    content.openAdd()
                                }
                                onScrubStarted: function(f) { root.beginScrub(r, f) }
                                onScrubMoved: function(f) { root.scrubTo(r, f) }
                                onScrubEnded: root.endScrub()
                                onMoonShowRequested: root.startMoonShow()
                                onDragStarted: listArea.beginDrag(index)
                                onDragMoved: function(offset) { listArea.moveDrag(offset) }
                                onDragEnded: listArea.endDrag()
                            }
                        }
                    }
                }
                }

                // ---- search

                // The settings gear, then the add button (or the search field).
                Row {
                    id: addRow
                    width: parent.width
                    spacing: Theme.spacingS

                    readonly property real mainWidth: width - 40 - spacing

                    Rectangle {
                        width: 40
                        height: 40
                        radius: Theme.cornerRadius / 2
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.onSurfaceVariant, 0.6)

                        DIcon {
                            anchors.centerIn: parent
                            name: "settings"
                            size: Theme.iconSizeSmall
                            color: Theme.surfaceText
                        }

                        StateLayer {
                            anchors.fill: parent
                            cornerRadius: parent.radius
                            onClicked: {
                                root.closePopout()
                                PopoutService.openSettingsWithTab("plugin:elsewhen")
                            }
                        }
                    }

                    Rectangle {
                        visible: !content.fieldShown
                        width: addRow.mainWidth
                        height: 40
                        radius: Theme.cornerRadius / 2
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.onSurfaceVariant, 0.6)

                        Row {
                            anchors.centerIn: parent
                            spacing: Theme.spacingM

                            StyledText {
                                text: "+"
                                font.pixelSize: Theme.fontSizeMedium
                                color: Theme.surfaceText
                            }

                            StyledText {
                                text: "Add a city"
                                font.pixelSize: Theme.fontSizeMedium
                                font.letterSpacing: 0.5
                                color: Theme.surfaceText
                            }
                        }

                        StateLayer {
                            anchors.fill: parent
                            cornerRadius: parent.radius
                            onClicked: content.openAdd()
                        }
                    }


                    DTextField {
                        id: searchField
                        visible: content.fieldShown
                        width: addRow.mainWidth
                        placeholderText: root.searchMode === "home" ? "Where are you?" : "Add a city"
                        leftIconName: root.searchMode === "home" ? "edit_location_alt" : "search"
                        showClearButton: true
                        onTextChanged: root.setQuery(text)
                        Keys.onEscapePressed: content.closeAdd()
                    }
                }

                Column {
                    width: parent.width
                    spacing: 2
                    visible: root.searchResults.length > 0

                    Repeater {
                        model: root.searchResults

                        delegate: Rectangle {
                            required property var modelData
                            width: parent.width
                            height: 40
                            radius: Theme.cornerRadius
                            color: Theme.chipSurface

                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: Theme.spacingM
                                anchors.verticalCenter: parent.verticalCenter

                                StyledText {
                                    text: modelData.label + (modelData.region ? ", " + modelData.region : "")
                                    font.pixelSize: Theme.fontSizeMedium
                                    color: Theme.surfaceText
                                }

                                StyledText {
                                    text: modelData.value.replace(/_/g, " ")
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.onSurfaceVariant
                                }
                            }

                            StateLayer {
                                anchors.fill: parent
                                onClicked: {
                                    root.pickResult(modelData)
                                    content.closeAdd()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
