import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "elsewhen"

    SelectionSetting {
        settingKey: "barStyle"
        label: "Bar style"
        description: "Omarchy style shows the day and time with a globe and weather icon, and an Omarchy-like popout. Cities style shows the times of your cities in the bar."
        options: [
            {label: "Omarchy (clock with icons)", value: "omarchy"},
            {label: "Cities in the bar", value: "cities"}
        ]
        defaultValue: "omarchy"
    }

    SelectionSetting {
        settingKey: "iconSide"
        label: "Icons next to the clock"
        description: "Omarchy style only: which side of the clock the globe and weather icons go"
        options: [
            {label: "Right of the clock", value: "right"},
            {label: "Left of the clock", value: "left"}
        ]
        defaultValue: "right"
    }

    SelectionSetting {
        settingKey: "timeFormat"
        label: "Time format"
        description: "Follow the DMS clock setting, or force 12 or 24 hours"
        options: [
            {label: "Follow DMS", value: "auto"},
            {label: "12-hour", value: "12"},
            {label: "24-hour", value: "24"}
        ]
        defaultValue: "auto"
    }

    SelectionSetting {
        settingKey: "pillCities"
        label: "Cities in the bar"
        description: "Cities style only: how many cities show next to the icon (the rest are in the popout)"
        options: [
            {label: "None (icon only)", value: "0"},
            {label: "1", value: "1"},
            {label: "2", value: "2"},
            {label: "3", value: "3"}
        ]
        defaultValue: "2"
    }

    ToggleSetting {
        settingKey: "showWeather"
        label: "Show weather"
        description: "Temperature per city from Open-Meteo (needs network; city names are sent to open-meteo.com)"
        defaultValue: true
    }

    SelectionSetting {
        settingKey: "units"
        label: "Temperature units"
        description: "Celsius or Fahrenheit"
        options: [
            {label: "Follow DMS", value: "auto"},
            {label: "Celsius", value: "C"},
            {label: "Fahrenheit", value: "F"}
        ]
        defaultValue: "auto"
    }

    SelectionSetting {
        settingKey: "greetingLanguage"
        label: "Greeting language"
        description: "The greeting shown when you hover a city"
        options: [
            {label: "City's own language", value: "local"},
            {label: "System language", value: "system"},
            {label: "English", value: "english"}
        ]
        defaultValue: "local"
    }
}
