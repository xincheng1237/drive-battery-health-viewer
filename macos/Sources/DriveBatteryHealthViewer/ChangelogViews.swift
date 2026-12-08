import SwiftUI

struct ChangelogView: View {
    var panelSize = CGSize(width: 650, height: 560)
    @Environment(\.displaySize) private var displaySize
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var releases: [ChangelogRelease] { ChangelogRelease.localized(for: model.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18 * displaySize.scale) {
            HStack {
                Text(model.t("changelog")).interfaceFont(.title2, weight: .semibold)
                Spacer()
                Button(model.t("done")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 22 * displaySize.scale) {
                    ForEach(releases) { release in
                        VStack(alignment: .leading, spacing: 10 * displaySize.scale) {
                            Text(L10n.format("version", model.language, release.version))
                                .interfaceFont(.headline)
                            ForEach(release.sections) { section in
                                if release.sections.count > 1 {
                                    Text(section.kind.title(for: model.language))
                                        .interfaceFont(.subheadline, weight: .semibold)
                                        .foregroundStyle(.secondary)
                                        .interfacePadding(.top, 2)
                                }
                                ForEach(section.items, id: \.self) { item in
                                    Label {
                                        Text(item).fixedSize(horizontal: false, vertical: true)
                                    } icon: {
                                        Image(systemName: section.kind.symbol)
                                            .foregroundStyle(.primary, section.kind.color)
                                            .frame(width: 18 * displaySize.scale)
                                            .accessibilityHidden(true)
                                    }
                                    .labelStyle(ChangelogRowLabelStyle(spacing: 8 * displaySize.scale))
                                }
                            }
                        }
                        if release.id != releases.last?.id { Divider() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .interfacePadding(.trailing, 14)
                .interfacePadding(.vertical, 12)
                .textSelection(.enabled)
                .background(ChangelogScrollBarStyle())
            }
            .mask(ScrollEdgeFade(length: 12 * displaySize.scale))
        }
        .interfacePadding(28)
        .frame(width: panelSize.width, height: panelSize.height)
    }
}

private struct ChangelogRowLabelStyle: LabelStyle {
    let spacing: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: spacing) {
            configuration.icon
            configuration.title
        }
    }
}

struct ChangelogRelease: Identifiable {
    var id: String { version }
    let version: String
    let sections: [ChangelogSection]

    static func localized(for language: AppLanguage) -> [ChangelogRelease] {
        [ChangelogRelease(version: applicationVersion, sections: [
            ChangelogSection(kind: .improvement, items: [
                L10n.text("release131SystemFullIcon", language),
                L10n.text("release131PowerVisibility", language),
                L10n.text("release131Persistence", language)
            ]),
            ChangelogSection(kind: .fix, items: [
                L10n.text("release131Native80Stability", language),
                L10n.text("release131MenuBarHeartbeat", language),
                L10n.text("release131AwakeDiagnostics", language),
                L10n.text("release131ExternalIOKit", language)
            ])
        ]), ChangelogRelease(version: "1.3", sections: [
            ChangelogSection(kind: .performance, items: [
                L10n.text("release13Monitoring", language),
                L10n.text("release13Performance", language),
                L10n.text("release13ComponentRefresh", language)
            ]),
            ChangelogSection(kind: .improvement, items: [
                L10n.text("release13AutomaticUpdates", language),
                L10n.text("release13UnconfirmedCharge", language),
                L10n.text("release13NarrowWindow", language)
            ]),
            ChangelogSection(kind: .fix, items: [
                L10n.text("release13ChargeEvidence", language),
                L10n.text("release13PowerUIStatus", language),
                L10n.text("release13TemporaryFull", language),
                L10n.text("release13IndependentError", language),
                L10n.text("release13PowerSource", language)
            ])
        ]), ChangelogRelease(version: "1.2", sections: [
            ChangelogSection(kind: .feature, items: [
                L10n.text("release12Design", language),
                L10n.text("release12Display", language),
                L10n.text("release112Calibration", language),
                L10n.text("release112SystemFull", language)
            ]),
            ChangelogSection(kind: .improvement, items: [
                L10n.text("release12Settings", language),
                L10n.text("release12Layout", language),
                L10n.text("release112Updater", language)
            ]),
            ChangelogSection(kind: .fix, items: [
                L10n.text("release112PauseFix", language),
                L10n.text("release12QuitFix", language)
            ])
        ])] + legacyLocalized(for: language)
    }

    private static func legacyLocalized(for language: AppLanguage) -> [ChangelogRelease] {
        switch L10n.effective(language) {
        case .simplifiedChinese:
            return releases(
                currentFeatures: [
                    "在 macOS 15.8 上新增 PowerUI 原生 80% 充电上限，仅开放系统实际支持的档位，并保持适配器供电。",
                    "为 iMac、Mac mini、Mac Studio 等桌面设备的“电池”部分设计了新的界面显示。"
                ],
                currentFixes: [],
                majorFeatures: [
                    "新增 Apple Silicon Mac 电池充电保护，支持 80% 至 100% 固定充电上限、“本次充满”以及启用保护期间持续可用的菜单栏状态与快捷控制。",
                    "新增可按时间范围导出的隐私友好诊断日志。",
                    "新增概览中的非正常关机次数与错误日志条目显示。",
                    "新增版本更新后的非打扰式更新日志提示。",
                    "新增“关于”页面中的检查更新入口，便于用户发现并使用更新功能。"
                ],
                majorImprovements: ["优化了概览中保存（导出）报告按钮的图标样式，使功能含义更加直观。", "优化了历史记录选择界面的按钮布局与多选操作体验。", "为内置 SSD 的“工作时间”增加说明，便于理解固件统计值与 Mac 实际使用时间的差异。"],
                latestFeatures: [
                    "增强外接存储设备的信息识别与只读检测兼容性。"
                ],
                latestFixes: [
                    "修复了外接硬盘热插拔、设备身份或 S.M.A.R.T. 字段匹配异常时，可能显示错误或旧数据的问题。",
                    "修复了硬件查询无响应、读取被取消或重复刷新时，界面可能停滞、更新旧结果或丢失 NVMe 数据的问题。"
                ],
                patchFeatures: [
                    "增强外接 USB、Thunderbolt 以及支持 SAT 透传的硬盘详细信息读取能力。"
                ],
                patchFixes: [
                    "修复了关闭主窗口后从程序坞重新打开应用时可能意外退出的问题。",
                    "修复了睡眠唤醒或存储控制器重置后，NVMe 实时读取可能继续使用失效接口的问题。",
                    "修复了首次启动并跟随系统语言时，顶部应用菜单名称可能显示为英文的问题。"
                ],
                features: [
                    "新增历史记录多选、全选、批量导出和批量删除功能。",
                    "新增对 macOS 26 及以上版本 Liquid Glass 界面效果的支持。",
                    "新增检查更新功能。"
                ],
                fixes: [
                    "修复了顶部系统菜单可能卡住、残留或重复显示窗口项目的问题。",
                    "修复了切换应用语言后，顶部菜单及其子菜单语言未能同步更新的问题。"
                ],
                previous: [
                    "修复重复刷新后 NVMe S.M.A.R.T. 数据消失的问题。",
                    "电量、充电状态、电源连接状态以及硬盘与电池温度改为自动实时更新。",
                    "统一硬盘与电池字段顺序，容量改用 mAh / Wh，并完善健康度说明。",
                    "调整应用图标安全边距。"
                ],
                initial: [
                    "推出原生 SwiftUI macOS 界面，支持深色模式与辅助功能。",
                    "加入硬盘与电池只读检测、历史记录、报告复制与导出。",
                    "支持 Intel 与 Apple 芯片的 Universal 2 构建。",
                    "支持七种语言、序列号隐私保护与报告字号调整。"
                ]
            )
        case .russian:
            return releases(
                currentFeatures: ["В macOS 15.8 добавлен системный предел PowerUI 80% с сохранением питания от адаптера; доступны только реально поддерживаемые системой уровни.", "Для раздела «Батарея» на настольных Mac, включая iMac, Mac mini и Mac Studio, создано новое оформление."],
                currentFixes: [],
                majorFeatures: ["Добавлена защита зарядки Apple Silicon Mac с фиксированными пределами от 80% до 100%, разовой полной зарядкой и быстрым управлением из строки меню при достижении заданного уровня.", "Добавлены конфиденциальные диагностические журналы с экспортом за выбранный период.", "В обзор накопителей добавлены значения небезопасных выключений и записей журнала ошибок.", "Добавлена ненавязчивая подсказка о журнале изменений после обновления приложения.", "На страницу «О программе» добавлена команда проверки обновлений, чтобы её было проще найти и использовать."],
                majorImprovements: ["Улучшен значок сохранения (экспорта) отчёта в обзоре, чтобы назначение функции было понятнее.", "Улучшены кнопки и выбор диапазона в режиме выбора записей истории.", "Для «Времени работы» встроенного SSD добавлено пояснение отличия от фактического времени использования Mac."],
                latestFeatures: ["Улучшены распознавание информации и совместимость диагностики внешних накопителей в режиме только для чтения."],
                latestFixes: ["Исправлена проблема, из-за которой при горячем подключении, ошибках идентификации устройства или сопоставления полей S.M.A.R.T. могли отображаться неверные либо устаревшие данные.", "Исправлена проблема, из-за которой при отсутствии ответа оборудования, отмене чтения или повторном обновлении интерфейс мог зависнуть, применить устаревший результат либо потерять данные NVMe."],
                patchFeatures: ["Расширено чтение подробных данных внешних дисков USB, Thunderbolt и устройств с поддержкой SAT passthrough."],
                patchFixes: ["Исправлена проблема, из-за которой приложение могло аварийно завершиться при повторном открытии из Dock после закрытия главного окна.", "Исправлена проблема, из-за которой после сна, пробуждения или сброса контроллера чтение NVMe могло использовать недействительный интерфейс.", "Исправлена проблема, из-за которой при первом запуске с системным языком название меню приложения могло отображаться на английском."],
                features: ["Добавлены множественный выбор, выбор всех записей, пакетный экспорт и пакетное удаление истории.", "Добавлена поддержка интерфейсного эффекта Liquid Glass в macOS 26 и более новых версиях.", "Добавлена проверка обновлений."],
                fixes: ["Исправлена проблема, из-за которой верхнее системное меню могло зависать, оставаться на экране или дублировать команды окна.", "Исправлена проблема, из-за которой верхнее меню и его подменю не меняли язык вместе с приложением."],
                previous: ["Исправлено исчезновение данных NVMe S.M.A.R.T. после повторного обновления.", "Заряд, состояние зарядки, питание и температуры диска и батареи обновляются автоматически.", "Поля диска и батареи упорядочены; ёмкость показывается в mAh / Wh.", "Размер значка приведён к стандартам macOS."],
                initial: ["Нативный интерфейс SwiftUI с тёмным режимом и функциями доступности.", "Диагностика диска и батареи только для чтения, история и экспорт отчётов.", "Поддержка Intel и Apple silicon в Universal 2.", "Семь языков, защита серийных номеров и настройка текста отчёта."]
            )
        case .french:
            return releases(
                currentFeatures: ["Ajout de la limite native PowerUI de 80 % sous macOS 15.8, tout en conservant l’alimentation par l’adaptateur et en ne proposant que le niveau réellement pris en charge.", "Nouvelle présentation de la section Batterie pour les Mac de bureau tels que l’iMac, le Mac mini et le Mac Studio."],
                currentFixes: [],
                majorFeatures: ["Ajout de la protection de charge des Mac Apple Silicon avec des limites fixes de 80 % à 100 %, une charge complète temporaire et des commandes rapides dans la barre des menus lorsque le niveau défini est atteint.", "Ajout de journaux de diagnostic respectueux de la vie privée, exportables par période.", "Ajout des arrêts non sécurisés et des entrées du journal d’erreurs dans l’aperçu des disques.", "Ajout d’une invite discrète vers les notes de version après les mises à jour.", "Ajout de la recherche de mises à jour dans la page À propos afin de rendre cette fonction plus facile à trouver et à utiliser."],
                majorImprovements: ["Amélioration de l’icône d’enregistrement (exportation) des rapports dans l’aperçu afin de mieux exprimer sa fonction.", "Amélioration des boutons et de la sélection par plage dans l’interface de sélection de l’historique.", "Ajout d’une explication au temps de fonctionnement du SSD interne afin de distinguer le comptage du micrologiciel du temps d’utilisation réel du Mac."],
                latestFeatures: ["Amélioration de l’identification des informations et de la compatibilité du diagnostic en lecture seule des stockages externes."],
                latestFixes: ["Correction d’un problème pouvant afficher des données erronées ou obsolètes après un branchement à chaud, une erreur d’identification du périphérique ou d’association des champs S.M.A.R.T.", "Correction d’un problème où une requête matérielle sans réponse, une lecture annulée ou des actualisations répétées pouvaient bloquer l’interface, appliquer un ancien résultat ou faire disparaître les données NVMe."],
                patchFeatures: ["Amélioration de la lecture des informations détaillées des disques externes USB, Thunderbolt et compatibles avec le relais SAT."],
                patchFixes: ["Correction d’un problème pouvant fermer inopinément l’app lors de sa réouverture depuis le Dock après la fermeture de la fenêtre principale.", "Correction d’un problème pouvant réutiliser une interface NVMe devenue invalide après la veille, le réveil ou la réinitialisation du contrôleur.", "Correction d’un problème pouvant afficher en anglais le nom du menu de l’app au premier lancement avec la langue système."],
                features: ["Ajout de la sélection multiple, de Tout sélectionner, de l’export groupé et de la suppression groupée dans l’historique.", "Ajout de la prise en charge de l’effet d’interface Liquid Glass sous macOS 26 et versions ultérieures.", "Ajout de la recherche de mises à jour."],
                fixes: ["Correction d’un problème pouvant bloquer ou laisser affiché le menu système supérieur, ou dupliquer les commandes de fenêtre.", "Correction d’un problème empêchant le menu supérieur et ses sous-menus de suivre la langue choisie dans l’app."],
                previous: ["Correction de la disparition des données NVMe S.M.A.R.T. après plusieurs actualisations.", "Le niveau de batterie, la charge, l’alimentation et les températures du disque et de la batterie se mettent à jour automatiquement.", "Ordre des champs harmonisé et capacités affichées en mAh / Wh.", "Taille de l’icône alignée sur les conventions macOS."],
                initial: ["Interface SwiftUI native avec mode sombre et accessibilité.", "Lecture seule des disques et de la batterie, historique et export des rapports.", "Compatibilité Intel et Apple silicon avec Universal 2.", "Sept langues, confidentialité des numéros de série et taille de rapport réglable."]
            )
        case .german:
            return releases(
                currentFeatures: ["Unter macOS 15.8 wurde die native PowerUI-Ladegrenze von 80 % ergänzt; das Netzteil bleibt verbunden und nur tatsächlich unterstützte Stufen sind auswählbar.", "Der Bereich „Batterie“ wurde für Desktop-Macs wie iMac, Mac mini und Mac Studio neu gestaltet."],
                currentFixes: [],
                majorFeatures: ["Batterieladeschutz für Apple-Silicon-Macs mit festen Grenzen von 80 % bis 100 %, einmaligem vollständigem Laden und Schnellsteuerung über die Menüleiste beim Erreichen des festgelegten Ladestands hinzugefügt.", "Datenschutzfreundliche Diagnoseprotokolle mit Zeitraumexport hinzugefügt.", "Unsichere Abschaltungen und Fehlerprotokolleinträge wurden zur Laufwerksübersicht hinzugefügt.", "Ein dezenter Hinweis auf die Versionshinweise nach App-Updates wurde hinzugefügt.", "Die Update-Suche wurde zur Info-Seite hinzugefügt, damit sie leichter zu finden und zu verwenden ist."],
                majorImprovements: ["Das Symbol zum Speichern (Exportieren) von Berichten in der Übersicht wurde verständlicher gestaltet.", "Schaltflächen und Bereichsauswahl in der Verlaufsauswahl wurden verbessert.", "Für die Betriebszeit der internen SSD wurde eine Erläuterung zum Unterschied zwischen Firmware-Zählung und tatsächlicher Mac-Nutzungszeit ergänzt."],
                latestFeatures: ["Die Informationserkennung und die Kompatibilität der schreibgeschützten Prüfung externer Speicher wurden verbessert."],
                latestFixes: ["Ein Problem wurde behoben, durch das bei Hot-Plug-Vorgängen sowie Fehlern bei Geräteidentität oder S.M.A.R.T.-Feldzuordnung falsche oder veraltete Daten angezeigt werden konnten.", "Ein Problem wurde behoben, durch das nicht antwortende Hardwareabfragen, abgebrochene Lesevorgänge oder wiederholte Aktualisierungen die Oberfläche blockieren, alte Ergebnisse anwenden oder NVMe-Daten ausblenden konnten."],
                patchFeatures: ["Das Auslesen detaillierter Informationen externer USB-, Thunderbolt- und SAT-Passthrough-Laufwerke wurde erweitert."],
                patchFixes: ["Ein Problem wurde behoben, durch das die App beim erneuten Öffnen aus dem Dock nach dem Schließen des Hauptfensters unerwartet beendet werden konnte.", "Ein Problem wurde behoben, durch das die NVMe-Abfrage nach Ruhezustand, Aufwachen oder Controller-Reset eine ungültige Schnittstelle weiterverwenden konnte.", "Ein Problem wurde behoben, durch das der Name des App-Menüs beim ersten Start mit Systemsprache auf Englisch erscheinen konnte."],
                features: ["Mehrfachauswahl, Alle auswählen, Sammelexport und Sammellöschen für Verlaufseinträge hinzugefügt.", "Unterstützung für den Liquid-Glass-Oberflächeneffekt ab macOS 26 hinzugefügt.", "Eine Funktion zur Suche nach Updates wurde hinzugefügt."],
                fixes: ["Ein Problem wurde behoben, durch das das obere Systemmenü hängen bleiben, sichtbar bleiben oder Fensterbefehle doppelt anzeigen konnte.", "Ein Problem wurde behoben, durch das das obere Menü und seine Untermenüs der in der App gewählten Sprache nicht folgten."],
                previous: ["Behoben: NVMe-S.M.A.R.T.-Daten verschwanden nach erneutem Aktualisieren.", "Akkustand, Ladezustand, Netzanschluss sowie Laufwerks- und Akkutemperatur werden automatisch aktualisiert.", "Feldreihenfolge vereinheitlicht und Kapazitäten als mAh / Wh dargestellt.", "Symbolgröße an macOS-Konventionen angepasst."],
                initial: ["Native SwiftUI-Oberfläche mit Dunkelmodus und Bedienungshilfen.", "Nur-Lese-Prüfung von Laufwerk und Akku, Verlauf und Berichtsexport.", "Universal-2-Unterstützung für Intel und Apple Chips.", "Sieben Sprachen, Schutz der Seriennummern und anpassbare Berichtsschrift."]
            )
        case .korean:
            return releases(
                currentFeatures: ["macOS 15.8에서 어댑터 전원을 유지하는 PowerUI 기본 80% 충전 한도를 추가하고 실제 지원되는 단계만 선택할 수 있게 했습니다.", "iMac, Mac mini, Mac Studio 등 데스크톱 Mac의 ‘배터리’ 영역을 위한 새로운 UI를 추가했습니다."],
                currentFixes: [],
                majorFeatures: ["Apple Silicon Mac에 80%~100% 고정 충전 한도, 이번에 완전히 충전, 설정 전력 도달 시 메뉴 막대 빠른 제어를 지원하는 배터리 충전 보호를 추가했습니다.", "선택한 기간을 내보낼 수 있는 개인정보 보호 진단 로그를 추가했습니다.", "드라이브 개요에 비정상 종료 횟수와 오류 로그 항목을 추가했습니다.", "앱 업데이트 후 업데이트 기록을 안내하는 간결한 팁을 추가했습니다.", "업데이트 기능을 더 쉽게 찾고 사용할 수 있도록 정보 화면에 업데이트 확인 항목을 추가했습니다."],
                majorImprovements: ["개요의 보고서 저장(내보내기) 아이콘을 기능이 더 명확하게 보이도록 개선했습니다.", "기록 선택 화면의 버튼과 범위 선택 조작을 개선했습니다.", "내장 SSD의 사용 시간에 펌웨어 집계값과 Mac의 실제 사용 시간의 차이를 설명하는 안내를 추가했습니다."],
                latestFeatures: ["외장 저장 장치의 정보 식별과 읽기 전용 검사 호환성을 개선했습니다."],
                latestFixes: ["핫 플러그, 장치 식별 또는 S.M.A.R.T. 필드 연결 오류로 잘못되거나 오래된 데이터가 표시될 수 있는 문제를 수정했습니다.", "하드웨어 조회 무응답, 읽기 취소 또는 반복 새로 고침 시 화면이 멈추거나 이전 결과가 반영되거나 NVMe 데이터가 사라질 수 있는 문제를 수정했습니다."],
                patchFeatures: ["외장 USB·Thunderbolt 드라이브와 SAT 패스스루 지원 드라이브의 상세 정보 읽기 기능을 강화했습니다."],
                patchFixes: ["기본 창을 닫은 뒤 Dock에서 앱을 다시 열 때 예기치 않게 종료될 수 있는 문제를 수정했습니다.", "잠자기·깨우기 또는 저장 장치 컨트롤러 재설정 후 NVMe 실시간 읽기가 무효화된 인터페이스를 계속 사용할 수 있는 문제를 수정했습니다.", "시스템 언어를 따르는 첫 실행에서 앱 메뉴 이름이 영어로 표시될 수 있는 문제를 수정했습니다."],
                features: ["기록 다중 선택, 모두 선택, 일괄 내보내기 및 일괄 삭제 기능을 추가했습니다.", "macOS 26 이상에서 Liquid Glass 인터페이스 효과 지원을 추가했습니다.", "업데이트 확인 기능을 추가했습니다."],
                fixes: ["상단 시스템 메뉴가 멈추거나 화면에 남거나 윈도우 항목을 중복 표시할 수 있는 문제를 수정했습니다.", "앱에서 선택한 언어에 맞춰 상단 메뉴와 하위 메뉴의 언어가 변경되지 않는 문제를 수정했습니다."],
                previous: ["반복 새로 고침 후 NVMe S.M.A.R.T. 데이터가 사라지는 문제를 수정했습니다.", "배터리 잔량, 충전 상태, 전원 연결 상태와 드라이브·배터리 온도가 자동으로 갱신됩니다.", "드라이브와 배터리 필드 순서를 통일하고 용량을 mAh / Wh로 표시합니다.", "앱 아이콘 크기를 macOS 규칙에 맞췄습니다."],
                initial: ["다크 모드와 손쉬운 사용을 지원하는 네이티브 SwiftUI 인터페이스.", "읽기 전용 드라이브·배터리 검사, 기록 및 보고서 내보내기.", "Intel 및 Apple 칩을 위한 Universal 2 지원.", "7개 언어, 일련번호 보호 및 보고서 글자 크기 조절."]
            )
        case .japanese:
            return releases(
                currentFeatures: ["macOS 15.8 で、電源アダプタ接続を維持する PowerUI ネイティブ 80% 上限を追加し、実際に対応する段階のみ選択可能にしました。", "iMac、Mac mini、Mac Studio などのデスクトップ Mac 向けに、「バッテリー」セクションの新しい表示を追加しました。"],
                currentFixes: [],
                majorFeatures: ["Apple Silicon Mac に、80%～100% の固定充電上限、今回だけ満充電、設定した残量に達したときのメニューバーからのクイック操作を備えた充電保護を追加しました。", "期間を指定して書き出せるプライバシー配慮型の診断ログを追加しました。", "ドライブの概要に、安全でないシャットダウン回数とエラーログエントリを追加しました。", "アプリ更新後に更新履歴を案内する控えめなヒントを追加しました。", "アップデート機能を見つけて使いやすくするため、このアプリについて画面にアップデート確認を追加しました。"],
                majorImprovements: ["概要のレポート保存（書き出し）アイコンを、機能がより明確に伝わるよう改善しました。", "履歴選択画面のボタンと範囲選択の操作性を改善しました。", "内蔵 SSD の「使用時間」に、ファームウェアの集計値と Mac の実際の使用時間の違いを示す説明を追加しました。"],
                latestFeatures: ["外付けストレージの情報識別と読み取り専用検査の互換性を改善しました。"],
                latestFixes: ["ホットプラグ、デバイス識別、または S.M.A.R.T. フィールドの対応に問題がある場合、誤ったデータや古いデータが表示されることがある問題を修正しました。", "ハードウェア照会の無応答、読み取りのキャンセル、または再更新時に、画面が停止する、古い結果が反映される、または NVMe データが消えることがある問題を修正しました。"],
                patchFeatures: ["外付け USB・Thunderbolt ドライブおよび SAT パススルー対応ドライブの詳細情報取得を強化しました。"],
                patchFixes: ["メインウインドウを閉じた後、Dock からアプリを再度開くと予期せず終了することがある問題を修正しました。", "スリープ、復帰、またはストレージコントローラのリセット後に、NVMe のリアルタイム読み取りが無効なインターフェイスを再利用することがある問題を修正しました。", "初回起動時にシステム言語を使用すると、アプリメニュー名が英語で表示されることがある問題を修正しました。"],
                features: ["履歴の複数選択、すべて選択、一括書き出し、一括削除を追加しました。", "macOS 26 以降の Liquid Glass インターフェイス効果に対応しました。", "アップデート確認機能を追加しました。"],
                fixes: ["上部のシステムメニューが固まる、残る、またはウインドウ項目が重複することがある問題を修正しました。", "アプリで選択した言語に上部メニューとサブメニューの言語が連動しない問題を修正しました。"],
                previous: ["再更新後に NVMe S.M.A.R.T. データが消える問題を修正しました。", "バッテリー残量、充電状態、電源接続状態、ドライブとバッテリーの温度を自動更新します。", "ドライブとバッテリーの項目順を統一し、容量を mAh / Wh で表示します。", "アプリアイコンのサイズを macOS の慣例に合わせました。"],
                initial: ["ダークモードとアクセシビリティに対応したネイティブ SwiftUI UI。", "読み取り専用のドライブ・バッテリー検査、履歴、レポート書き出し。", "Intel と Apple チップに対応する Universal 2。", "7 言語、シリアル番号保護、レポート文字サイズ調整に対応。"]
            )
        case .english, .system:
            return releases(
                currentFeatures: ["Added the native PowerUI 80% limit on macOS 15.8 while keeping adapter power available and allowing only the level the system can enforce.", "Added a new Battery-section design for desktop Macs such as iMac, Mac mini, and Mac Studio."],
                currentFixes: [],
                majorFeatures: ["Added Apple Silicon Mac charge protection with fixed limits from 80% to 100%, a one-time full-charge override, and quick menu-bar controls when the set level is reached.", "Added privacy-friendly diagnostic logs with time-range export.", "Added unsafe-shutdown and error-log-entry values to the drive overview.", "Added a quiet release-notes prompt after app updates.", "Added a Check for Updates entry to the About page so the update feature is easier to find and use."],
                majorImprovements: ["Improved the icon for saving (exporting) reports in Overview so its purpose is clearer.", "Improved button sizing and range selection in the history selection interface.", "Added an explanation for internal SSD operating time to clarify the difference between firmware accounting and the Mac’s actual usage time."],
                latestFeatures: ["Improved information identification and read-only diagnostic compatibility for external storage."],
                latestFixes: ["Fixed an issue where hot-plugging or mismatched device identity or S.M.A.R.T. fields could display incorrect or stale data.", "Fixed an issue where unresponsive hardware queries, canceled reads, or repeated refreshes could stall the interface, apply stale results, or hide NVMe data."],
                patchFeatures: ["Expanded detailed information reading for external USB and Thunderbolt drives and drives with SAT pass-through support."],
                patchFixes: ["Fixed an issue where the app could quit unexpectedly when reopened from the Dock after closing the main window.", "Fixed an issue where NVMe live reading could reuse an invalid interface after sleep, wake, or a storage-controller reset.", "Fixed an issue where the application menu name could appear in English on first launch while following the system language."],
                features: ["Added multi-selection, Select All, batch export, and batch deletion for history records.", "Added support for Liquid Glass interface effects on macOS 26 and later.", "Added update checking."],
                fixes: ["Fixed an issue where the top system menu could become stuck, remain visible, or duplicate Window commands.", "Fixed an issue where the top menu and its submenus did not follow the language selected in the app."],
                previous: ["Fixed NVMe S.M.A.R.T. values disappearing after repeated refreshes.", "Battery level, charging state, power connection, and drive and battery temperatures now update automatically.", "Aligned drive and battery field order and display capacities as mAh / Wh.", "Adjusted the app icon safe area."],
                initial: ["Native SwiftUI interface with Dark Mode and accessibility support.", "Read-only drive and battery scans, history, report copy, and export.", "Universal 2 support for Intel and Apple silicon Macs.", "Seven languages, serial-number privacy, and adjustable report text."]
            )
        }
    }

    private static func releases(
        currentFeatures: [String],
        currentFixes: [String],
        majorFeatures: [String],
        majorImprovements: [String],
        latestFeatures: [String],
        latestFixes: [String],
        patchFeatures: [String],
        patchFixes: [String],
        features: [String],
        fixes: [String],
        previous: [String],
        initial: [String]
    ) -> [ChangelogRelease] {
        let previousFeatures = previous.indices.contains(2) ? [previous[1], previous[2]] : []
        let previousFixes = previous.indices.contains(3) ? [previous[0], previous[3]] : previous
        let headlineFeatures = majorFeatures.first.map { [$0] } ?? []
        let remainingMajorFeatures = Array(majorFeatures.dropFirst())
        var currentSections = [
            ChangelogSection(
                kind: .feature,
                items: headlineFeatures + currentFeatures + remainingMajorFeatures
            ),
            ChangelogSection(kind: .improvement, items: majorImprovements)
        ]
        if !currentFixes.isEmpty {
            currentSections.append(ChangelogSection(kind: .fix, items: currentFixes))
        }
        return [
            ChangelogRelease(version: "1.1", sections: currentSections),
            ChangelogRelease(version: "1.0.6", sections: [
                ChangelogSection(kind: .feature, items: patchFeatures + latestFeatures),
                ChangelogSection(kind: .fix, items: patchFixes + latestFixes)
            ]),
            ChangelogRelease(version: "1.0.5", sections: [
                ChangelogSection(kind: .feature, items: features),
                ChangelogSection(kind: .fix, items: fixes)
            ]),
            ChangelogRelease(version: "1.0.4", sections: [
                ChangelogSection(kind: .feature, items: previousFeatures),
                ChangelogSection(kind: .fix, items: previousFixes)
            ]),
            ChangelogRelease(version: "1.0.0", sections: [ChangelogSection(kind: .historical, items: initial)])
        ]
    }
}

struct ChangelogSection: Identifiable {
    var id: ChangelogItemKind { kind }
    let kind: ChangelogItemKind
    let items: [String]
}

enum ChangelogItemKind: String, Identifiable {
    var id: String { rawValue }
    case feature
    case improvement
    case performance
    case fix
    case historical

    var symbol: String {
        switch self {
        case .feature: return "checkmark.circle.fill"
        case .improvement: return "wand.and.stars"
        case .performance: return "speedometer"
        case .fix: return "wrench.and.screwdriver.fill"
        case .historical: return "checkmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .feature: return .green
        case .improvement: return .blue
        case .performance: return .teal
        case .fix: return .orange
        case .historical: return .green
        }
    }

    func title(for language: AppLanguage) -> String {
        switch (self, L10n.effective(language)) {
        case (.feature, .simplifiedChinese): return "新增功能"
        case (.improvement, .simplifiedChinese): return "优化改进"
        case (.fix, .simplifiedChinese): return "问题修复"
        case (.feature, .russian): return "Новые функции"
        case (.improvement, .russian): return "Улучшения"
        case (.fix, .russian): return "Исправления"
        case (.feature, .french): return "Nouveautés"
        case (.improvement, .french): return "Améliorations"
        case (.fix, .french): return "Correctifs"
        case (.feature, .german): return "Neue Funktionen"
        case (.improvement, .german): return "Verbesserungen"
        case (.fix, .german): return "Fehlerbehebungen"
        case (.feature, .korean): return "새로운 기능"
        case (.improvement, .korean): return "개선 사항"
        case (.fix, .korean): return "문제 수정"
        case (.feature, .japanese): return "新機能"
        case (.improvement, .japanese): return "改善"
        case (.fix, .japanese): return "修正"
        case (.feature, .english), (.feature, .system): return "New Features"
        case (.improvement, .english), (.improvement, .system): return "Improvements"
        case (.fix, .english), (.fix, .system): return "Fixes"
        case (.performance, _): return L10n.text("changelogPerformance", language)
        case (.historical, _): return ""
        }
    }
}
