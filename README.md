# Horizon 2.0

Personal, noncommercial iPhone weather app. Select a city at the top, or opt into a single approximate location lookup. The first launch shows New York until you choose. Tap an hour or open Graph and slide across the chart to preview the scene. Select a day to explore its hourly forecast. Radar shows historical precipitation frames, not storm warnings or predictions.

Forecasts and city searches use [Open-Meteo](https://open-meteo.com/) under its [noncommercial API terms](https://open-meteo.com/en/terms). Weather data is presented with formatting and unit conversions under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). City data is based on GeoNames. [RainViewer](https://www.rainviewer.com/) provides radar tiles over Apple Maps. Location is optional. Opening radar sends the viewed map region to the map providers. Recent city searches you select and the last named forecast are stored locally.

Generate with XcodeGen and build with Xcode 26 for iOS 18+. GitHub Actions runs simulator tests and uploads Horizon-Unsigned.ipa. Sign with a matching certificate and provisioning profile before installation. No embedded API keys, private entitlements or background location.

## Widgets and signing

Keep the HorizonWidgets extension when signing. Both dev.ipavault.horizon and dev.ipavault.horizon.widgets must be signed for the same team with compatible provisioning profiles. A signer that strips extensions will remove the widgets. Configure a city and units using Edit Widget. The widget looks up forecasts independently, without sharing app storage. Tapping opens the selected city. Home Screen supports small, medium and large layouts. Lock Screen supports circular, inline and rectangular layouts.

## Alerts

Open Alerts for a U.S. location to read National Weather Service bulletins. Opt in to notifications for one fixed point. Horizon checks every three minutes in the foreground and requests opportunistic background refresh. iOS controls timing. Notifications are for actual warnings and Severe or Extreme bulletins, with updates identified by NWS ID. Reopen the app after force-quitting. There is no APNs server. Never rely on Horizon for emergency delivery. Open-Meteo thunderstorm outlooks are forecasts, not official alerts.

The app sends selected coordinates to api.weather.gov. Turning on alerts stores the selected point locally until you turn them off. A widget uses the provided city or postal code to search Open-Meteo. The widget defaults to New York and Fahrenheit.

## Artwork

The original transparent renders in Art were made with Blender 5.3. Run blender -b --factory-startup -P sculpt.py -- from this folder to regenerate the full set into work/render. Copy the PNGs into Art before rebuilding.
