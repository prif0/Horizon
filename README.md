# Horizon 3.0

Personal, noncommercial iPhone weather app. Select a city at the top, or opt into a single approximate location lookup. The first launch shows New York until you choose. Tap the temperature or weather sculpture to adjust Puff print. Choose Places to search, save multiple locations with +, or remove them. Tap any hour to preview the scene and use Day graph, Precipitation or a daily row to open a full day. Swipe the dates to reach the preceding week, swipe metrics to switch measurements, and drag over the plot to inspect a time. Temperature, feels like, precipitation amount, wind and humidity support quarter-hour and hourly intervals. Precipitation probability stays hourly.

[Open-Meteo history](https://open-meteo.com/en/docs) consists of model estimates. In some regions quarter-hour values are interpolated from hourly data. The day view uses local calendar boundaries and includes 23- and 25-hour days. Amounts and probabilities describe the interval ending at the provider timestamp. Missing values display as dashes. Radar shows historical precipitation frames, not storm warnings or predictions.

Forecasts and city searches use [Open-Meteo](https://open-meteo.com/) under its [noncommercial API terms](https://open-meteo.com/en/terms). Weather data is presented with formatting and unit conversions under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). City data is based on GeoNames. [Iowa State IEM](https://mesonet.agron.iastate.edu/ogc/) supplies US NEXRAD reflectivity at five-minute offsets and one-hour MRMS precipitation totals. Select Global for [RainViewer](https://www.rainviewer.com/) tiles. Both use Apple Maps. Regional defaults use approximate bounds. Location is optional. Opening radar sends the viewed map region to the map providers. Recent city searches you select and the last named forecast are stored locally.

Generate with XcodeGen and build with Xcode 26 for iOS 18+. GitHub Actions runs simulator tests and uploads Horizon-Unsigned.ipa. Sign with a matching certificate and provisioning profile before installation. No embedded API keys, private entitlements or background location.

## Widgets and signing

Keep the HorizonWidgets extension when signing. Both dev.ipavault.horizon and dev.ipavault.horizon.widgets must be signed for the same team with compatible provisioning profiles. A signer that strips extensions will remove the widgets. Configure a city and units using Edit Widget. The widget looks up forecasts independently, without sharing app storage. Tapping opens the selected city. Home Screen supports small, medium and large layouts. Lock Screen supports circular, inline and rectangular layouts.

## Alerts

Open Alerts for a U.S. location to read National Weather Service bulletins. Opt in to notifications for one fixed point. Horizon checks every three minutes in the foreground and requests opportunistic background refresh. iOS controls timing. Notifications are for actual warnings and Severe or Extreme bulletins, with updates identified by NWS ID. Reopen the app after force-quitting. There is no APNs server. Never rely on Horizon for emergency delivery. Open-Meteo thunderstorm outlooks are forecasts, not official alerts.

The app sends selected coordinates to api.weather.gov. Turning on alerts stores the selected point locally until you turn them off. A widget uses the provided city or postal code to search Open-Meteo. The widget defaults to New York and Fahrenheit.

## Artwork

The original transparent renders in Art were made with Blender 5.3. Run `blender -b --factory-startup -P sculpt.py --` from this folder to regenerate work/render/Horizon.blend and the puffed glyphs. Set HORIZON_ALL=1 to render weather scenes too. Choose a Type scene and adjust the Puff print displacement strength in Modifiers. Zero restores the classic shape. The camera and lights are already set. Copy the desired PNGs into Art before rebuilding. The editable studio is distributed separately so it adds no weight to the IPA.

## Motion

A press lifts the sculpture using a native button style. On release each glyph has a short staggered keyframe response. A matched highlight tracks the current page and an interactive zoom links each day to its chart. Reduce Motion turns off the lift, wave and custom zoom. The implementation uses SwiftUI directly. References include [Apple’s spring session](https://developer.apple.com/videos/play/wwdc2023/10158/), [fluid transitions](https://developer.apple.com/videos/play/wwdc2024/10145/), [Emil Kowalski’s examples](https://emilkowal.ski/ui/good-vs-great-animations), [FluidInterfacesSwiftUI](https://github.com/FradSer/FluidInterfacesSwiftUI), [GetStream](https://github.com/GetStream/swiftui-spring-animations), [Pow](https://github.com/EmergeTools/Pow) and [Swift Charts selection](https://swiftwithmajid.com/2023/07/18/mastering-charts-in-swiftui-selection/).
