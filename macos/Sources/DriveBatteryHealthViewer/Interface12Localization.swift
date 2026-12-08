import Foundation

extension L10n {
    static let interface12Tables: [AppLanguage: [String: String]] = {
        let languages: [AppLanguage] = [.english, .simplifiedChinese, .russian, .french, .german, .korean, .japanese]
        let rows: [String: [String]] = [
            "chargeProtectionHoldingNotice": ["Power is connected. The charge limit is active, so charging is paused.", "已连接电源，充电上限保护正在生效，当前暂停充电。", "Питание подключено. Зарядка приостановлена действующим ограничением заряда.", "Alimentation branchée. La limite de charge est active et suspend la recharge.", "Netzteil angeschlossen. Die aktive Ladegrenze pausiert das Laden.", "전원이 연결되어 있습니다. 충전 상한 보호가 작동하여 충전이 일시 중지되었습니다.", "電源に接続されています。充電上限保護が働いているため、充電を一時停止しています。"],
            "helperAdapterObservation": [
                "The charge helper detects a power adapter.",
                "充电辅助程序检测到电源适配器。",
                "Помощник зарядки обнаружил адаптер питания.",
                "L’assistant de charge détecte un adaptateur secteur.",
                "Das Ladehilfsprogramm erkennt ein Netzteil.",
                "충전 도우미가 전원 어댑터를 감지했습니다.",
                "充電ヘルパーが電源アダプタを検出しています。"
            ],
            "powerUIWaitingBelowFull": [
                "The app will try to restore the charge limit when the battery is below 100% and power is connected.",
                "电量低于 100% 且接通电源后，将尝试恢复限充。",
                "Приложение попытается восстановить ограничение, когда заряд будет ниже 100 % и питание будет подключено.",
                "L’app tentera de rétablir la limite lorsque la batterie sera sous 100 % et que l’alimentation sera branchée.",
                "Die App versucht, die Ladegrenze bei einem Akkustand unter 100 % und angeschlossenem Netzteil wiederherzustellen.",
                "배터리 잔량이 100% 미만이고 전원이 연결되면 충전 한도를 복원합니다.",
                "充電量が100%未満で電源に接続されると、充電上限の復元を試みます。"
            ],
            "helperStatusUnconfirmed": [
                "Waiting for a current report from the charge helper. Charge protection is unconfirmed.",
                "暂未收到充电辅助程序的有效状态，无法确认充电保护是否生效。",
                "Ожидаются актуальные данные от помощника зарядки. Работа защиты пока не подтверждена.",
                "En attente d’un état récent de l’assistant de charge. La protection reste à confirmer.",
                "Aktueller Status des Ladehilfsprogramms ausstehend. Der Ladeschutz ist noch nicht bestätigt.",
                "충전 도우미의 최신 상태를 기다리고 있습니다. 충전 보호가 작동 중인지 아직 확인할 수 없습니다.",
                "充電ヘルパーからの最新の報告を待っています。充電保護の状態は未確認です。"
            ],
            "privacyNotice": ["Hide serial numbers in the interface, history, and exported reports.", "在界面、历史及导出报告中隐藏序列号。", "Скрывать серийные номера в интерфейсе, истории и экспортированных отчётах.", "Masque les numéros de série dans l’interface, l’historique et les rapports exportés.", "Seriennummern in Oberfläche, Verlauf und exportierten Berichten ausblenden.", "화면, 기록 및 내보낸 보고서에서 일련번호를 숨깁니다.", "画面・履歴・書き出したレポートのシリアル番号を隠します。"],
            "displaySize": ["Display size", "显示大小", "Размер интерфейса", "Taille d’affichage", "Darstellungsgröße", "화면 표시 크기", "表示サイズ"],
            "displaySize_small": ["Small", "小", "Мелкий", "Petite", "Klein", "작게", "小"],
            "displaySize_standard": ["Standard", "标准", "Обычный", "Standard", "Standard", "기본", "標準"],
            "displaySize_large": ["Large", "大", "Крупный", "Grande", "Groß", "크게", "大"],
            "displaySize_extraLarge": ["Extra Large", "特大", "Очень крупный", "Très grande", "Sehr groß", "아주 크게", "特大"],
            "automaticallyCheckForUpdates": ["Check for updates automatically", "自动检查更新", "Автоматически проверять обновления", "Rechercher automatiquement les mises à jour", "Automatisch nach Updates suchen", "자동으로 업데이트 확인", "アップデートを自動で確認"],
            "availableUpdateTitle": ["Version %@ is available", "发现新版本 %@", "Доступна версия %@", "La version %@ est disponible", "Version %@ ist verfügbar", "새 버전 %@ 사용 가능", "バージョン %@ を利用できます"],
            "availableUpdateMessage": ["Download the latest version to get fixes and improvements.", "新版本已可下载，包含修复与改进。", "Новая версия с исправлениями и улучшениями готова к загрузке.", "La nouvelle version contient des correctifs et des améliorations.", "Die neue Version mit Korrekturen und Verbesserungen steht zum Download bereit.", "수정 사항과 개선 사항이 포함된 새 버전을 다운로드할 수 있습니다.", "修正と改善を含む新しいバージョンをダウンロードできます。"],
            "viewAvailableUpdate": ["View Update", "查看更新", "Посмотреть обновление", "Voir la mise à jour", "Update ansehen", "업데이트 보기", "アップデートを表示"],
            "softwareUpdates": ["Software Updates", "软件更新", "Обновления", "Mises à jour", "Softwareupdates", "소프트웨어 업데이트", "ソフトウェアアップデート"],
            "increaseReportFont": ["Larger report text", "放大报告文字", "Увеличить текст отчёта", "Agrandir le texte du rapport", "Berichtstext vergrößern", "보고서 글자 크게", "レポートの文字を大きく"],
            "decreaseReportFont": ["Smaller report text", "缩小报告文字", "Уменьшить текст отчёта", "Réduire le texte du rapport", "Berichtstext verkleinern", "보고서 글자 작게", "レポートの文字を小さく"],
            "resetReportFont": ["Reset report text size", "恢复报告默认字号", "Сбросить размер текста", "Rétablir la taille du texte", "Berichtsschrift zurücksetzen", "보고서 기본 글자 크기", "レポートの文字サイズを戻す"],
            "aboutSummary": ["View drive and battery health, manage charge protection, and read saved reports.", "查看硬盘与电池健康，管理充电保护与历史报告。", "Состояние накопителей и батареи, защита зарядки и сохранённые отчёты.", "Consultez la santé des disques et de la batterie, gérez la charge et retrouvez vos rapports.", "Laufwerks- und Akkuzustand, Ladeschutz und gespeicherte Berichte im Überblick.", "디스크와 배터리 상태를 확인하고 충전 보호와 저장된 보고서를 관리합니다.", "ドライブとバッテリーの状態、充電保護、保存したレポートをまとめて管理。"],
            "overviewLimitations": ["Device information is provided by macOS and device firmware.", "设备信息由 macOS 与设备固件提供。", "Данные предоставлены macOS и прошивкой устройства.", "Les informations proviennent de macOS et du micrologiciel de l’appareil.", "Die Gerätedaten stammen von macOS und der Gerätefirmware.", "기기 정보는 macOS와 기기 펌웨어에서 제공합니다.", "デバイス情報は macOS とデバイスのファームウェアから取得します。"],
            "driveWorkingTimeExplanation": ["Drive operating time is the cumulative value reported by its firmware.", "工作时间来自硬盘固件的累计统计。", "Время работы — накопленный счётчик прошивки накопителя.", "Le temps de fonctionnement correspond au cumul du micrologiciel du disque.", "Die Betriebszeit ist der kumulierte Zähler der Laufwerksfirmware.", "작동 시간은 디스크 펌웨어의 누적 통계입니다.", "稼働時間はドライブのファームウェアによる累積値です。"],
            "batteryHealthExplanation": ["Battery health uses the calibrated value supplied by macOS.", "电池健康度采用 macOS 提供的校准值。", "Здоровье батареи основано на откалиброванном значении macOS.", "La santé de la batterie utilise la valeur étalonnée fournie par macOS.", "Der Akkuzustand verwendet den kalibrierten Wert von macOS.", "배터리 건강도는 macOS가 제공하는 보정값을 사용합니다.", "バッテリーの状態は macOS の校正値を使用します。"],
            "intelOpenBatterySettings": ["Open Battery Settings", "打开电池设置", "Открыть настройки аккумулятора", "Ouvrir les réglages de batterie", "Batterieeinstellungen öffnen", "배터리 설정 열기", "バッテリー設定を開く"],
            "release112Calibration": ["Detects system battery calibration and explains the charging state with a menu bar icon and status message.", "新增系统电池校准状态识别，通过菜单栏图标及状态说明，帮助用户了解系统充电状态。", "Определяется калибровка аккумулятора, а значок и текст в строке меню поясняют состояние зарядки.", "L’étalonnage de la batterie est détecté et l’état de charge est expliqué par une icône et un message dans la barre des menus.", "Die Akku-Kalibrierung wird erkannt und der Ladezustand über ein Menüleistensymbol und einen Hinweis erklärt.", "시스템 배터리 보정을 감지하고 메뉴 막대 아이콘과 상태 설명으로 충전 상태를 안내합니다.", "バッテリー校正を検出し、メニューバーのアイコンと状態説明で充電状況を示します。"],
            "release112SystemFull": ["Recognizes temporary charging from macOS Charge to Full Now while keeping the existing charge limit.", "支持识别 macOS“立即充满电”的临时充电状态，同时保留原有的充电上限设置。", "Распознаётся временная зарядка по команде macOS «Зарядить полностью сейчас», а установленный лимит сохраняется.", "La charge temporaire lancée par macOS est reconnue et la limite de charge définie est conservée.", "Vorübergehendes Laden über „Jetzt vollständig laden“ in macOS wird erkannt, während das Ladelimit erhalten bleibt.", "macOS의 ‘지금 완전히 충전’ 상태를 감지하고 기존 충전 한도를 유지합니다.", "macOS の「今すぐフル充電」による一時充電を検出し、充電上限設定を保持します。"],
            "release12Layout": ["Refined layout and typography for easier reading across window sizes and display settings.", "优化界面布局与文字排版，改善不同窗口大小及显示设置下的阅读体验。", "Компоновка и оформление текста улучшены для разных размеров окна и настроек отображения.", "La mise en page et la typographie ont été améliorées pour faciliter la lecture selon la taille de la fenêtre et les réglages d’affichage.", "Layout und Typografie wurden für unterschiedliche Fenster- und Darstellungsgrößen verbessert.", "다양한 창 크기와 화면 표시 설정에서 읽기 쉽도록 배치와 글자 배열을 개선했습니다.", "さまざまなウインドウサイズや表示設定で読みやすくなるよう、レイアウトと文字組みを改善しました。"],
            "release112Updater": ["Improved in-app updates so you can read release notes, download updates and install them from the app.", "优化应用内更新功能，支持查看更新内容、下载并安装更新。", "В приложении можно читать описание обновлений, загружать и устанавливать их.", "La mise à jour intégrée permet de consulter les nouveautés, de télécharger et d’installer les mises à jour.", "Die integrierte Updatefunktion zeigt Versionshinweise an und ermöglicht Download und Installation.", "앱에서 업데이트 내용을 확인하고 다운로드 및 설치할 수 있도록 개선했습니다.", "アプリ内で更新内容の確認、ダウンロード、インストールができるように改善しました。"],
            "release112PauseFix": ["Fixed a false charge protection failure message during system battery calibration or a temporary full charge.", "修复系统进行电池校准或临时允许充满电时，应用可能错误提示充电保护失败的问题。", "Устранено ошибочное сообщение о сбое защиты во время калибровки или временной полной зарядки.", "Correction d’une fausse alerte de protection de charge pendant l’étalonnage ou une charge complète temporaire.", "Eine falsche Ladeschutz-Fehlermeldung bei der Kalibrierung oder einer vorübergehenden Vollladung wurde behoben.", "배터리 보정 또는 일시 완충 중 충전 보호 실패가 잘못 표시되던 문제를 수정했습니다.", "バッテリー校正中や一時的な満充電時に、充電保護の失敗が誤表示される問題を修正しました。"],
            "release131SystemFullIcon": [
                "Unified the menu bar icon for system temporary full charging with the existing battery style, and refined the release notes scrollbar.",
                "统一系统临时充满电时的菜单栏图标样式，使其与现有电池图标保持一致，并优化更新日志滚动条交互。",
                "Значок временной полной зарядки в строке меню приведён к единому стилю с остальными значками батареи, а полоса прокрутки журнала изменений доработана.",
                "Harmonisation de l’icône de charge complète temporaire du système dans la barre des menus avec les autres icônes de batterie, et amélioration de la barre de défilement des notes de version.",
                "Das Menüleistensymbol für vorübergehendes vollständiges Laden durch das System wurde an den Stil der übrigen Akkusymbole angepasst und die Bildlaufleiste der Versionshinweise verfeinert.",
                "시스템 일시 완충 시 표시되는 메뉴 막대 아이콘을 기존 배터리 아이콘 스타일과 통일하고, 업데이트 기록 스크롤 막대 동작을 다듬었습니다.",
                "システムの一時的な満充電時に表示されるメニューバーアイコンを既存のバッテリーアイコンと統一し、更新履歴のスクロールバーを調整しました。"
            ],
            "release131PowerVisibility": [
                "Automatically closes the menu bar popover and fades out the icon when power is unplugged or unknown, while keeping system override and calibration notices in Overview.",
                "拔除电源或供电状态未知时自动收起菜单栏弹窗并淡出图标，同时在概览中保留系统临时满充与校准说明。",
                "При отключении питания или неизвестном статусе питания всплывающее окно автоматически закрывается и значок плавно скрывается, а пояснения о временной зарядке и калибровке остаются в обзоре.",
                "Fermeture automatique de la fenêtre contextuelle et disparition progressive de l’icône lorsque l’alimentation est débranchée ou incertaine, tout en conservant les explications sur la charge temporaire et l’étalonnage dans Aperçu.",
                "Beim Trennen des Netzteils oder bei unklarem Stromstatus schließt sich das Menüleisten-Popover automatisch und das Symbol wird ausgeblendet, während Hinweise zu vorübergehendem Laden und Kalibrierung in der Übersicht erhalten bleiben.",
                "전원을 분리하거나 전원 상태가 불명확하면 메뉴 막대 팝오버를 자동으로 닫고 아이콘을 서서히 숨기며, 개요에서는 시스템 일시 완충 및 보정 안내를 계속 표시합니다.",
                "電源が抜かれたり電源状態が不明になったりするとメニューバーのポップオーバーを自動的に閉じてアイコンをフェードアウトさせつつ、概要にはシステムの一時満充電と校正の説明を残します。"
            ],
            "release131Persistence": [
                "Hardened atomic file writes for charge protection settings and status, and prevented unbounded growth of saved history.",
                "加固充电保护配置与状态文件的原子写入，并限制历史记录无限增长。",
                "Усилена атомарная запись файлов настроек и состояния защиты зарядки, а также предотвращён бесконечный рост сохранённой истории.",
                "Renforcement de l’écriture atomique des fichiers de réglage et d’état de protection de charge, et limitation de l’historique enregistré afin d’éviter une croissance illimitée.",
                "Atomares Schreiben von Ladeschutz-Einstellungen und -Statusdateien wurde gehärtet und ein unbegrenztes Anwachsen gespeicherter Verlaufsdaten verhindert.",
                "충전 보호 설정 및 상태 파일의 원자적 쓰기를 강화하고 저장된 기록이 무한히 늘어나지 않도록 제한했습니다.",
                "充電保護の設定および状態ファイルのアトミック書き込みを強化し、履歴の無制限な増加を抑えました。"
            ],
            "release131Native80Stability": [
                "Fixed macOS 15.8 native 80% charge limit handling to distinguish system optimized-charging pauses from app control, avoiding false error messages and unintended Charge to Full This Time triggers.",
                "改进 macOS 15.8 原生 80% 充电上限稳定性，准确区分系统优化充电停充与应用接管状态，消除误报红字并避免系统暂停期间误触发“本次充满”。",
                "Повышена стабильность нативного лимита 80 % в macOS 15.8: приостановка оптимизированной зарядкой системы корректно отличается от управления приложением, что устраняет ложные ошибки и случайный запуск разовой полной зарядки.",
                "Amélioration de la stabilité de la limite native à 80 % sur macOS 15.8 : les pauses de charge optimisée du système sont distinguées du contrôle de l’app, évitant les fausses alertes et le déclenchement involontaire de Charger complètement cette fois.",
                "Die Stabilität des nativen 80-%-Ladelimits unter macOS 15.8 wurde verbessert: Systempausen beim optimierten Laden werden zuverlässig von der App-Steuerung unterschieden, was Fehlermeldungen und versehentliches Auslösen von „Diesmal vollständig laden“ verhindert.",
                "macOS 15.8 네이티브 80% 충전 한도의 안정성을 개선해 시스템의 최적화된 충전 일시 중지와 앱 제어를 정확히 구분하고, 잘못된 오류 표시 및 시스템 일시 중지 중 의도치 않은 ‘이번에 완전히 충전’ 실행을 방지합니다.",
                "macOS 15.8 のネイティブ 80% 充電上限の安定性を改善し、システムの最適化された充電による一時停止とアプリ制御を正確に区別して、誤ったエラー表示や一時停止中の意図しない「今回だけ満充電」の動作を防ぎます。"
            ],
            "release131MenuBarHeartbeat": [
                "Increased status heartbeat tolerance to stop the menu bar icon from occasionally flickering or hiding.",
                "放宽状态心跳容错，修复菜单栏图标偶发闪隐的问题。",
                "Увеличен допуск интервала подтверждения статуса, чтобы значок в строке меню больше не мигал и не пропадал.",
                "Tolérance accrue pour le signal d’activité de l’état afin d’éviter que l’icône de la barre des menus ne clignote ou ne disparaisse ponctuellement.",
                "Die Toleranz für Status-Heartbeats wurde erhöht, um gelegentliches Flackern oder Ausblenden des Menüleistensymbols zu verhindern.",
                "상태 하트비트 허용 범위를 넓혀 메뉴 막대 아이콘이 간헐적으로 깜박이거나 사라지는 문제를 수정했습니다.",
                "状態ハートビートの許容時間を広げ、メニューバーアイコンがまれに点滅したり消えたりする問題を修正しました。"
            ],
            "release131AwakeDiagnostics": [
                "Measured polling delay diagnostics against system awake time to eliminate false alerts after lid-closed sleep.",
                "改为按系统清醒时间统计轮询延迟告警，过滤合盖休眠导致的误报。",
                "Диагностика задержек опроса теперь измеряется по времени бодрствования системы, что исключает ложные предупреждения после сна с закрытой крышкой.",
                "La détection des retards d’interrogation est désormais mesurée selon le temps d’éveil du système afin d’éviter les fausses alertes après la mise en veille capot fermé.",
                "Abfrageverzögerungen werden nun anhand der aktiven Wachzeit des Systems gemessen, um Fehlalarme nach dem Ruhezustand mit geschlossenem Deckel zu vermeiden.",
                "폴링 지연 진단을 시스템 깨어 있는 시간 기준으로 측정해 덮개를 닫은 잠자기 후 발생하는 잘못된 경고를 제거했습니다.",
                "ポーリング遅延の診断をシステム稼働時間で計測するようにし、クラムシェルでのスリープ復帰後に発生する誤報をなくしました。"
            ],
            "release131ExternalIOKit": [
                "Eliminated unnecessary IOKit warnings when no external drives are connected.",
                "消除未连接外置硬盘时产生的多余 IOKit 警告日志。",
                "Устранены лишние предупреждения IOKit при отсутствии подключённых внешних накопителей.",
                "Suppression des avertissements IOKit superflus lorsqu’aucun disque externe n’est connecté.",
                "Überflüssige IOKit-Warnungen bei nicht angeschlossenen externen Laufwerken wurden behoben.",
                "외장 드라이브가 연결되어 있지 않을 때 불필요하게 기록되던 IOKit 경고를 제거했습니다.",
                "外付けドライブが接続されていないときに不要な IOKit 警告が記録される問題を解消しました。"
            ],
            "release13Monitoring": ["Refined charge monitoring to reduce redundant data updates in the background.", "优化充电状态监测机制，减少后台监测过程中不必要的重复数据更新。", "Оптимизирован мониторинг зарядки и сокращены повторные обновления данных в фоновом режиме.", "La surveillance de la charge évite davantage de mises à jour répétées en arrière-plan.", "Die Ladeüberwachung vermeidet überflüssige Datenaktualisierungen im Hintergrund.", "충전 상태 감시를 개선해 백그라운드에서 불필요하게 데이터를 갱신하는 횟수를 줄였습니다.", "充電状態の監視を改善し、バックグラウンドでの重複したデータ更新を減らしました。"],
            "release13NarrowWindow": ["The app window can be made narrower for easier use in split-screen and multi-window layouts.", "优化窗口尺寸适配，支持将应用窗口调整至更窄的宽度，提升分屏与多窗口使用效率。", "Окно можно сделать уже для удобной работы в режиме разделённого экрана и с несколькими окнами.", "La fenêtre peut être réduite en largeur pour faciliter l’utilisation en écran partagé ou avec plusieurs fenêtres.", "Das App-Fenster lässt sich schmaler einstellen, um geteilte Bildschirme und mehrere Fenster besser zu nutzen.", "앱 창을 더 좁게 조절할 수 있어 분할 화면과 여러 창을 함께 사용하기 편리합니다.", "ウインドウをより狭くできるようにし、分割表示や複数ウインドウでの操作性を高めました。"],
            "release13TemporaryFull": ["Fixed the menu bar showing Charge to Full This Time as active before it was confirmed.", "修复“本次充满”尚未确认生效时，菜单栏可能提前显示已开启的问题。", "Устранено преждевременное отображение разовой полной зарядки в строке меню до подтверждения.", "Correction d’un affichage prématuré de la charge complète ponctuelle dans la barre des menus avant sa confirmation.", "Die Menüleiste zeigt „Diesmal vollständig laden“ erst nach der Bestätigung als aktiv an.", "‘이번에 완전히 충전’이 확인되기 전에 메뉴 막대에 활성 상태가 표시되던 문제를 수정했습니다.", "「今回だけ満充電」が確認される前に、メニューバーで有効と表示される問題を修正しました。"],
            "release13IndependentError": ["Fixed a menu bar issue that could hide other charge protection errors while macOS temporarily paused protection.", "修复系统临时暂停充电保护时，菜单栏可能未能正确显示其他充电保护故障的问题。", "Устранена ошибка, скрывавшая другие сбои защиты зарядки в строке меню при временной приостановке защиты системой.", "Correction d’un problème pouvant masquer d’autres erreurs de protection de charge dans la barre des menus lorsque macOS suspendait la protection.", "Ein Fehler wurde behoben, durch den andere Ladeschutzfehler in der Menüleiste während einer Systempause ausgeblendet werden konnten.", "시스템이 충전 보호를 일시 중지할 때 다른 충전 보호 오류가 메뉴 막대에 표시되지 않던 문제를 수정했습니다.", "システムが充電保護を一時停止したときに、メニューバーで別の充電保護エラーが表示されないことがある問題を修正しました。"],
            "changelogPerformance": ["Performance", "性能提升", "Производительность", "Performances", "Leistung", "성능 개선", "パフォーマンス"],
            "release13UnconfirmedCharge": ["The app and menu bar consistently show “Awaiting confirmation” until the charging setting is confirmed.", "完善充电保护状态提示，尚未确认充电设置是否生效时，应用与菜单栏将统一显示“待确认”状态。", "Пока применение настройки зарядки не подтверждено, приложение и строка меню показывают «Ожидает подтверждения».", "L’application et la barre des menus affichent « À confirmer » tant que le réglage de charge n’a pas été confirmé.", "App und Menüleiste zeigen „Bestätigung ausstehend“, solange die Ladeeinstellung noch nicht bestätigt wurde.", "충전 설정이 적용되었는지 확인되기 전에는 앱과 메뉴 막대에 모두 ‘확인 대기’를 표시합니다.", "充電設定が有効か確認できるまで、アプリとメニューバーの両方に「確認待ち」と表示します。"],
            "release13Performance": ["Reduced interface refreshes when charging status stays the same for smoother operation over time.", "减少充电状态未发生变化时的界面重复刷新，提升应用持续运行时的流畅度。", "Сокращены повторные обновления интерфейса при неизменном состоянии зарядки для более плавной работы приложения.", "L’interface se rafraîchit moins souvent lorsque l’état de charge ne change pas, pour rester plus fluide au fil du temps.", "Bei unverändertem Ladestatus wird die Oberfläche seltener aktualisiert, damit die App länger flüssig bleibt.", "충전 상태가 그대로일 때 화면 갱신을 줄여 앱을 오래 실행해도 더 부드럽게 동작합니다.", "充電状態が変わらないときの表示更新を減らし、アプリを起動したままでも滑らかに動作するようにしました。"],
            "release13ComponentRefresh": ["Optimized how charge protection components are checked to reduce unnecessary refreshes.", "优化充电保护组件的状态检查机制，降低不必要的刷新开销。", "Проверка компонентов защиты зарядки требует меньше лишних обновлений.", "La vérification des composants de protection de charge entraîne moins d’actualisations inutiles.", "Die Statusprüfung der Ladeschutzkomponenten vermeidet unnötige Aktualisierungen.", "충전 보호 구성 요소의 상태 확인을 개선해 불필요한 갱신 부담을 줄였습니다.", "充電保護コンポーネントの状態確認を改善し、不要な表示更新を減らしました。"],
            "release13PowerUIStatus": ["Fixed an incorrect “Charge limit reached” status when battery calibration or temporary full charging was unclear.", "修复系统电池校准或临时充满电状态不明确时，错误显示“已到达充电上限”的问题。", "Устранено ошибочное сообщение о достижении лимита при неизвестном состоянии калибровки или временной полной зарядки.", "Correction du message « Limite de charge atteinte » lorsque l’état de l’étalonnage ou de la charge complète temporaire était incertain.", "Die falsche Anzeige „Ladelimit erreicht“ bei unklarem Kalibrierungs- oder Vollladestatus wurde behoben.", "배터리 보정 또는 일시 완충 상태가 불명확할 때 ‘충전 한도 도달’을 잘못 표시하던 문제를 수정했습니다.", "バッテリー校正や一時的な満充電の状態が不明なときに「充電上限に到達」と誤表示する問題を修正しました。"],
            "release13AutomaticUpdates": ["Automatically checks for updates and shows a reminder in Overview. Dismiss the reminder or turn automatic checks off in Settings.", "新增支持自动检查更新，发现新版本时在概览页面显示提醒，支持关闭提醒或在设置中禁用自动检查。", "Добавлена автоматическая проверка обновлений с уведомлением в обзоре. Его можно закрыть, а проверку отключить в настройках.", "La recherche automatique affiche un rappel dans Aperçu. Le rappel peut être fermé et la recherche désactivée dans Réglages.", "Automatische Updateprüfungen zeigen neue Versionen in der Übersicht an. Der Hinweis lässt sich schließen und die Prüfung in den Einstellungen deaktivieren.", "업데이트를 자동으로 확인하고 새 버전이 있으면 개요에 알림을 표시합니다. 알림을 닫거나 설정에서 자동 확인을 끌 수 있습니다.", "更新を自動で確認し、新しいバージョンが見つかると概要にお知らせを表示します。お知らせを閉じたり、設定で自動確認をオフにしたりできます。"],
            "release13ChargeEvidence": ["Fixed a false charge limit confirmation based on the previous setting after changing the limit.", "修复修改充电上限后，应用仍可能根据上一次设置错误判断已达到充电上限的问题。", "Устранено ошибочное подтверждение лимита по предыдущей настройке после изменения предела зарядки.", "Correction d’une confirmation erronée de la limite fondée sur l’ancien réglage après sa modification.", "Eine falsche Bestätigung des Ladelimits anhand der vorherigen Einstellung nach einer Änderung wurde behoben.", "충전 한도 변경 후 이전 설정을 기준으로 한도 도달을 잘못 판단하던 문제를 수정했습니다.", "充電上限を変更した後、以前の設定に基づいて上限到達と誤判定する問題を修正しました。"],
            "release13PowerSource": ["Fixed inaccurate power connection status that could make Overview, History and exported reports disagree with macOS.", "修复部分情况下电源连接状态显示不准确，导致概览、历史及导出报告与 macOS 系统信息不一致的问题。", "Исправлено неточное состояние питания, из-за которого обзор, история и экспорт могли расходиться с данными macOS.", "Correction de l’état de l’alimentation lorsque les données d’Aperçu, de l’historique et des exports différaient de celles de macOS.", "Eine ungenaue Stromversorgungsanzeige, durch die Übersicht, Verlauf und Exporte von macOS abweichen konnten, wurde behoben.", "전원 연결 상태가 부정확해 개요, 기록, 내보낸 보고서가 macOS 정보와 다르던 문제를 수정했습니다.", "電源接続状態が不正確で、概要・履歴・書き出したレポートが macOS の情報と一致しないことがある問題を修正しました。"],
            "release12Display": ["Added four interface sizes and quick text size controls for saved reports.", "新增四档界面显示大小，并支持快捷调整历史报告的文字大小。", "Добавлены четыре размера интерфейса и быстрая настройка размера текста сохранённых отчётов.", "Ajout de quatre tailles d’interface et d’un réglage rapide du texte des rapports enregistrés.", "Vier Darstellungsgrößen und eine schnelle Anpassung der Schriftgröße gespeicherter Berichte wurden hinzugefügt.", "화면 크기 네 단계와 기록 보고서의 글자 크기 빠른 조절을 추가했습니다.", "4 段階の表示サイズと、履歴レポートの文字サイズをすばやく調整する機能を追加しました。"],
            "release12Settings": ["Improved top navigation and grouped About, release notes and update checks in Settings.", "优化顶部导航与功能入口，将关于信息、更新日志和检查更新统一整合至设置页面。", "Улучшена верхняя навигация, а сведения о приложении, журнал изменений и проверка обновлений собраны в настройках.", "La navigation supérieure a été améliorée. À propos, notes de version et recherche de mises à jour sont réunis dans Réglages.", "Die obere Navigation wurde verbessert. App-Infos, Versionshinweise und Updates sind in den Einstellungen gebündelt.", "상단 탐색을 개선하고 앱 정보, 업데이트 기록, 업데이트 확인을 설정에 모았습니다.", "上部ナビゲーションを改善し、アプリ情報・更新履歴・更新確認を設定にまとめました。"],
            "release12Design": ["Redesigned the interface and the buttons for switching between Overview, History and Settings for a cleaner, easier experience.", "全新升级UI设计，重构概览、历史和设置的切换按钮，提升美观度与操作效率。", "Обновлены интерфейс и кнопки перехода между обзором, историей и настройками для более удобной работы.", "L’interface et les boutons d’Aperçu, Historique et Réglages ont été repensés pour une navigation plus agréable et efficace.", "Die Oberfläche und die Navigation zwischen Übersicht, Verlauf und Einstellungen wurden für eine einfachere Bedienung neu gestaltet.", "인터페이스와 개요, 기록, 설정 전환 버튼을 새롭게 디자인해 사용성을 높였습니다.", "UI と概要・履歴・設定の切り替えボタンを刷新し、見やすさと操作性を高めました。"],
            "release12QuitFix": ["Fixed an issue that could prevent the app from quitting normally after opening the release notes.", "修复打开更新日志后，应用可能无法正常退出的问题。", "Устранена ошибка, из-за которой приложение могло не закрываться после открытия журнала изменений.", "Correction d’un problème pouvant empêcher de quitter l’application après l’ouverture des notes de version.", "Ein Fehler beim Beenden der App nach dem Öffnen der Versionshinweise wurde behoben.", "업데이트 기록을 연 뒤 앱이 정상 종료되지 않을 수 있던 문제를 수정했습니다.", "更新履歴を開いた後、アプリを正常に終了できないことがある問題を修正しました。"],
        ]
        var result: [AppLanguage: [String: String]] = [:]
        for (index, language) in languages.enumerated() {
            result[language] = rows.mapValues { $0[index] }
        }
        return result
    }()
}
