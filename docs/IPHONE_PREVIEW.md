# OROM 0.5.8 · iPhone (санҷиши маҳаллӣ)

Ин содироти алоҳида барои iPhone 13 mini аст. APK-и Android ва рӯйхати дороиҳои он тағйир намеёбанд. Ин файлҳо **IPA, нашри TestFlight ё далели бозӣ дар дастгоҳи воқеӣ нестанд**.

**Барои муҳандис:** Python 3.11+, Godot 4.6.3 Standard ва қолаби расмии iOS-и ҳамин версия. Аз ҳамон нусхаи бозии 0.5.8 истифода баред, ки дороиҳои APK дар он пурра омода шудаанд. Скрипт агар манбаи интихобшуда намерасад, корро қатъ мекунад; ягон дороиро бо намунаи сабук иваз намекунад. Шохаи махфии Team, сертификат ё профил лозим нест, то мустақилона захираҳоро санҷед.

```sh
python3 tools/prepare_ios_preview.py --project /path/to/hydrated-058 --stage ../orom-ios-stage
mkdir ../orom-ios-xcode
godot --headless --path ../orom-ios-stage --editor --import
godot --headless --path ../orom-ios-stage --export-debug "iPhone Preview" "$(cd ../orom-ios-xcode && pwd)/OROM.xcodeproj"
python3 tools/check_ios_project.py ../orom-ios-xcode --finish
```

Санҷиш чор қимати интихоби захираҳоро аз Android мегирад, версияи LAN-ро айнан `orom-panj-yozgand/11` нигоҳ медорад ва аз WebRTC 1.2.2-и санҷидашуда танҳо вобастагии лозими муҳаррир ва iPhone-и воқеиро мегирад. Дар Linux барои санҷиши охир LLVM install-name-tool зарур аст; агар набошад, ҳамон санҷишро дар Mac пеш аз сохтани барнома иҷро кунед. Бастаи Simulator барои ин ҳадаф пешбинӣ нашудааст.

**Барои насби воқеӣ:** дар Mac бо Xcode-и мувофиқ лоиҳаро кушоед, iPhone-ро интихоб кунед ва дар Signing & Capabilities Team-и ҳақиқии худ ва агар зарур бошад bundle ID-и нодири худро гузоред. Дар iPhone Developer Mode-ро фаъол карда аз Xcode Run кунед. Дастрасии шабакаи маҳаллиро барои пайваст шудан ба Android иҷозат диҳед; микрофон танҳо барои овоз аст. Санҷиши ниҳоӣ: ду дастгоҳ дар як Wi-Fi/hotspot, Android мизбон, iPhone меҳмон бо IP; дар ҳар ду дастгоҳ вуруд, ҳаракат ва телефонро санҷед. Ин санҷишро ягон санҷиши Linux иваз намекунад.

[Роҳнамои расмии Godot](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_ios.html) · [Xcode: насб ва санҷиш дар дастгоҳ](https://developer.apple.com/documentation/xcode/running-your-app-in-simulator-or-on-a-device) · [Apple: дастрасӣ ба шабакаи маҳаллӣ](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)
