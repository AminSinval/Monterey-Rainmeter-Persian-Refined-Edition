; ===== Chande (USD in Toman) - shared data, colors =====
[Variables]
FontName=SF Pro Display
ColorBG=28,28,30,255
ColorStroke=255,255,255,22
ColorText=255,255,255,255
ColorMuted=142,142,147,255
ColorDown=90,168,116,255
ColorUp=235,87,87,255
ColorFlat=160,160,165,255
; Source: iran-market (TGJU) - refreshed every 30 min on their side
FeedURL=https://raw.githubusercontent.com/iran-market/iran-market.github.io/main/data/popular.json
Symbol=USD_IRR_FREE
; checks the feed every 300 seconds (skin Update = 1000 ms)
FeedRate=300

[MeasureFeed]
Measure=WebParser
URL=#FeedURL#
RegExp=(?siU)"symbol":\s*"#Symbol#".*"price":\s*(-?[\d.]+).*"change":\s*(-?[\d.]+)
UpdateRate=#FeedRate#
CodePage=65001
Timeout=15

[MeasurePriceRaw]
Measure=WebParser
URL=[MeasureFeed]
StringIndex=1

[MeasureChangeRaw]
Measure=WebParser
URL=[MeasureFeed]
StringIndex=2

; ---- formatted price: 295000 -> 295,000 ----
[MeasurePrice]
Measure=Calc
Formula=[MeasurePriceRaw]
RegExpSubstitute=1
Substitute="^0$":"---","^(\d{1,3})(\d{3})(\d{3})$":"\1,\2,\3","^(\d+)(\d{3})$":"\1,\2"

; ---- absolute change: -3970 -> 3,970 ----
[MeasureChange]
Measure=Calc
Formula=Abs([MeasureChangeRaw])
RegExpSubstitute=1
Substitute="^0$":"0","^(\d{1,3})(\d{3})(\d{3})$":"\1,\2,\3","^(\d+)(\d{3})$":"\1,\2"

; ---- direction: arrow + color ----
[MeasureDirection]
Measure=Calc
Formula=[MeasureChangeRaw]
IfCondition=MeasureDirection < 0
IfTrueAction=[!HideMeterGroup Up][!ShowMeterGroup Down][!SetOption MeterChange FontColor "#ColorDown#"][!UpdateMeter MeterChange][!Redraw]
IfCondition2=MeasureDirection > 0
IfTrueAction2=[!HideMeterGroup Down][!ShowMeterGroup Up][!SetOption MeterChange FontColor "#ColorUp#"][!UpdateMeter MeterChange][!Redraw]
IfCondition3=MeasureDirection = 0
IfTrueAction3=[!HideMeterGroup Down][!HideMeterGroup Up][!SetOption MeterChange FontColor "#ColorFlat#"][!UpdateMeter MeterChange][!Redraw]
