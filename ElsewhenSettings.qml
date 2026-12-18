import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Modules.Settings.Widgets

PluginSettings {
    id: root
    pluginId: "elsewhen"

    // What shows in the bar. Nothing here changes the popout.
    SettingsCard {
        title: "Bar"
        iconName: "toolbar"

        ToggleSetting {
            settingKey: "showClock"
            label: "Show the day and time"
            description: "A clock such as \"Friday 16:40\" in the bar"
            defaultValue: true
        }

        SelectionSetting {
            settingKey: "pillCities"
            label: "Cities in the bar"
            description: "Show the time in your first cities next to the clock. The rest are in the popout."
            options: [
                {label: "None", value: "0"},
                {label: "1", value: "1"},
                {label: "2", value: "2"},
                {label: "3", value: "3"},
                {label: "4", value: "4"},
                {label: "5", value: "5"},
                {label: "6", value: "6"}
            ]
            defaultValue: "0"
        }

        ToggleSetting {
            settingKey: "barShowWeather"
            label: "Show the weather icon"
            description: "The weather of your own city, next to the globe icon"
            defaultValue: true
        }

        SelectionSetting {
            settingKey: "iconSide"
            label: "Icons next to the clock"
            description: "Which side of the clock and cities the globe and weather icons go"
            options: [
                {label: "Right", value: "right"},
                {label: "Left", value: "left"}
            ]
            defaultValue: "right"
        }

        SelectionSetting {
            settingKey: "barTimeFormat"
            label: "Time format in the bar"
            description: "For the clock and the cities in the bar"
            options: [
                {label: "Same as the popout", value: "same"},
                {label: "Follow DMS", value: "auto"},
                {label: "12-hour", value: "12"},
                {label: "24-hour", value: "24"}
            ]
            defaultValue: "same"
        }
    }

    // What shows when you click the widget. Nothing here changes the bar.
    SettingsCard {
        title: "Popout"
        iconName: "web_asset"

        SelectionSetting {
            settingKey: "popupLayout"
            label: "Layout"
            description: "Detailed: a centered title, and the date and time zone on a second line under each city. Compact: smaller cards with the offset next to the name."
            options: [
                {label: "Detailed", value: "omarchy"},
                {label: "Compact", value: "original"}
            ]
            defaultValue: "omarchy"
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

        ToggleSetting {
            settingKey: "showGreeting"
            label: "Show greetings"
            description: "Replace the date with a greeting while you hover a city"
            defaultValue: true
        }

        SelectionSetting {
            settingKey: "greetingLanguage"
            label: "Greeting language"
            description: "Which language the greeting is in"
            options: [
                {label: "City's own language", value: "local"},
                {label: "System language", value: "system"},
                {label: "English", value: "english"}
            ]
            defaultValue: "local"
        }

        ToggleSetting {
            settingKey: "greetingShowLanguage"
            label: "Name the greeting's language"
            description: "Add the language after a greeting in the city's own language, such as \"- Urdu\". English greetings never get a label."
            defaultValue: true
        }
    }
}
