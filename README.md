# Horizon

Personal, noncommercial iPhone weather app. Select a city at the top, or opt into a single approximate location lookup. The first launch shows New York until you choose. Tap an hour or slide across the chart to preview the scene. Select a day to explore its hourly forecast. Radar shows historical precipitation frames, not storm warnings or predictions.

Forecasts and city searches use [Open-Meteo](https://open-meteo.com/) under its [noncommercial API terms](https://open-meteo.com/en/terms). Weather data is presented with formatting and unit conversions under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). City data is based on GeoNames. [RainViewer](https://www.rainviewer.com/) provides radar tiles over Apple Maps. Location is optional. Opening radar sends the viewed map region to the map providers. Recent city searches you select and the last named forecast are stored locally.

Generate with XcodeGen and build with Xcode 26 for iOS 18+. GitHub Actions runs simulator tests and uploads Horizon-Unsigned.ipa. Sign with a matching certificate and provisioning profile before installation. No embedded API keys, private entitlements or background location.
