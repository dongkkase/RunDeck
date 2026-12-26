import Foundation

public struct IconBadge: Codable, Equatable, Sendable {
    public let icon: CommandIcon
    public let tint: IconTint?

    public init(_ icon: CommandIcon, tint: IconTint? = nil) {
        self.icon = icon
        self.tint = tint
    }
}

public enum IconTint: String, CaseIterable, Codable, Sendable {
    case red, coral, orange, gold, green, mint, sky, blue, indigo, violet, pink, silver

    public var name: String { AppLanguage.current.iconLabel("tint.\(rawValue)") }
}

public enum IconCategory: String, CaseIterable, Sendable {
    case development, devices, network, files, actions, settings, accounts, media, work, markers

    public var name: String { AppLanguage.current.iconLabel("category.\(rawValue)") }
}

public enum CommandIcon: String, Codable, CaseIterable, Sendable {
    case terminal, build, tests, python, branch, swift, bug, package
    case deploy, tools, cpu, app, json, editor, merge, tag
    case container, pipeline, archiveBuild, install, testFlight, experiment, commandKey, project

    case mac, laptop, phone, tablet, watch, tv, android, simulator
    case apple, display, screenShare, vision, keyboard, mouse, printer, headphones
    case earbuds, speaker, cable, memory, battery, charger, flashDrive, sdCard

    case server, drive, globe, network, wifi, cloud, browser, link
    case antenna, signal, router, ethernet, upload, download, cloudSync, hosting
    case remote, tunnel, vpn, speed, offline, sftp, request, response

    case folder, file, document, archive, book, library, clipboard, search
    case trash, database, dataTable, backup, zip, logs, duplicate, save
    case openFolder, sendFile, pdf, scan, qr, barcode, list, layers

    case play, stop, pause, restart, sync, bolt, timer, sparkles
    case repeatTask, shuffle, runAll, fastForward, power, sleep, wake, clock
    case alarm, calendar, hourglass, history, automation, steps, queue, target

    case settings, sliders, toggle, filter, key, lock, unlock, shield
    case fingerprint, face, password, signature, certificate, hidden, preview, firewall
    case toolsGear, repair, diagnostics, performance, brightness, darkMode, locale, accessibility

    case user, team, admin, login, logout, premium, free, trial
    case expired, store, payment, subscription, cash, dollar, won, wallet
    case bank, cart, purchase, discount, reward, ads, receipt, membership

    case game, music, photo, film, palette, camera, video, audio
    case microphone, volume, mute, radio, podcast, playlist, record, clapper
    case capture, crop, resize, brush, pen, text, art, scissors

    case chart, pie, trend, report, task, briefcase, note, pin
    case flag, bookmark, mail, inbox, chat, message, call, notification
    case bellOff, broadcast, location, map, compass, building, home, education

    case star, heart, success, error, warning, info, question, badge
    case trophy, diamond, hexagon, puzzle, leaf, paw, tortoise, hare
    case fish, bird, mountain, car, bicycle, train, coffee, moon

    public var symbol: String { details.symbol }
    public var name: String { name(in: .current) }

    func name(in language: AppLanguage) -> String { language.iconLabel("icon.\(rawValue)") }
    public var tint: IconTint { details.tint }
    public var category: IconCategory { details.category }

    // Keep the original on-disk icon field readable by builds with the first 48 symbols.
    var isOriginal: Bool {
        switch self {
        case .terminal, .build, .tests, .python, .branch, .swift, .bug, .package,
             .deploy, .tools, .cpu, .app, .mac, .laptop, .phone, .tablet,
             .watch, .tv, .server, .drive, .globe, .network, .wifi, .cloud,
             .folder, .file, .document, .archive, .book, .library, .calendar, .clipboard,
             .search, .trash, .sync, .settings, .play, .bolt, .timer, .chart,
             .star, .heart, .game, .music, .photo, .film, .palette, .sparkles: true
        default: false
        }
    }

    private var details: (category: IconCategory, symbol: String, tint: IconTint, aliases: String) {
        switch self {
        case .terminal: (.development, "terminal.fill", .indigo, "shell bash zsh command 콘솔 명령어")
        case .build: (.development, "hammer.fill", .blue, "build xcode gradle ios android 망치 컴파일")
        case .tests: (.development, "testtube.2", .green, "test qa unit 검증 실험")
        case .python: (.development, "chevron.left.forwardslash.chevron.right", .gold, "python code js javascript 파이썬 코드")
        case .branch: (.development, "arrow.triangle.branch", .coral, "git branch 소스 버전 분기")
        case .swift: (.development, "swift", .orange, "iOS macOS 스위프트")
        case .bug: (.development, "ladybug.fill", .pink, "bug debug 버그 오류")
        case .package: (.development, "shippingbox.fill", .gold, "package npm yarn node dependencies 모듈 상자")
        case .deploy: (.development, "arrow.up.circle.fill", .green, "deploy release publish upload 출시")
        case .tools: (.development, "wrench.and.screwdriver.fill", .sky, "tools utility 수리 공구")
        case .cpu: (.development, "cpu", .mint, "cpu chip 하드웨어 칩")
        case .app: (.development, "app.dashed", .pink, "app application 프로그램")
        case .json: (.development, "curlybraces", .blue, "config code 중괄호 설정")
        case .editor: (.development, "pencil.and.outline", .violet, "editor ide vscode 작성 코드")
        case .merge: (.development, "arrow.triangle.merge", .green, "git merge 머지")
        case .tag: (.development, "tag.fill", .orange, "git tag version 버전 릴리스")
        case .container: (.development, "cube.fill", .sky, "docker container compose 도커 큐브")
        case .pipeline: (.development, "point.3.connected.trianglepath.dotted", .pink, "ci cd pipeline workflow git 자동 배포")
        case .archiveBuild: (.development, "shippingbox.and.arrow.backward.fill", .indigo, "rollback revert 되돌리기 복구")
        case .install: (.development, "square.and.arrow.down.fill", .green, "install download 앱 다운로드")
        case .testFlight: (.development, "airplane", .blue, "testflight beta ios 비행기")
        case .experiment: (.development, "flask.fill", .mint, "lab test beta 플라스크")
        case .commandKey: (.development, "command", .silver, "command hotkey keyboard shortcuts 커맨드")
        case .project: (.development, "square.stack.3d.up.fill", .gold, "project stack layers 스택 레이어")

        case .mac: (.devices, "desktopcomputer", .violet, "desktop macos 맥 데스크톱")
        case .laptop: (.devices, "laptopcomputer", .sky, "macbook laptop 맥북")
        case .phone: (.devices, "iphone", .mint, "iphone ios mobile device 아이폰 실기기")
        case .tablet: (.devices, "ipad", .indigo, "ipad ios tablet 아이패드 실기기")
        case .watch: (.devices, "applewatch", .gold, "applewatch watchos 시계")
        case .tv: (.devices, "tv", .coral, "television tvos 애플티비 화면")
        case .android: (.devices, "candybarphone", .green, "android adb pixel galaxy apk 갤럭시 실기기")
        case .simulator: (.devices, "ipad.and.iphone", .blue, "simulator emulator ios android 에뮬레이터")
        case .apple: (.devices, "apple.logo", .silver, "mac ios 애플")
        case .display: (.devices, "display.2", .sky, "monitor screens 디스플레이 화면")
        case .screenShare: (.devices, "rectangle.on.rectangle.angled", .violet, "screen share mirror 미러링")
        case .vision: (.devices, "visionpro.fill", .indigo, "visionos vr headset 헤드셋")
        case .keyboard: (.devices, "keyboard.fill", .mint, "keyboard key input 입력")
        case .mouse: (.devices, "computermouse.fill", .orange, "mouse pointer 포인터")
        case .printer: (.devices, "printer.fill", .silver, "printer print 인쇄")
        case .headphones: (.devices, "headphones", .pink, "headphones headset 오디오")
        case .earbuds: (.devices, "airpodspro", .sky, "airpods bluetooth 에어팟")
        case .speaker: (.devices, "hifispeaker.fill", .gold, "speaker audio sound 사운드")
        case .cable: (.devices, "cable.connector", .blue, "cable usb 연결")
        case .memory: (.devices, "memorychip.fill", .green, "memory ram 램")
        case .battery: (.devices, "battery.75", .green, "battery power 전원")
        case .charger: (.devices, "powerplug.fill", .orange, "plug charger power 전원 플러그")
        case .flashDrive: (.devices, "externaldrive.connected.to.line.below.fill", .violet, "usb 외장 디스크 저장장치")
        case .sdCard: (.devices, "sdcard.fill", .coral, "sd card 카메라")

        case .server: (.network, "server.rack", .orange, "backend server api localhost 백엔드")
        case .drive: (.network, "externaldrive.fill", .blue, "disk drive storage 디스크 용량")
        case .globe: (.network, "globe", .blue, "web world www 지구")
        case .network: (.network, "network", .mint, "network internet 인터넷")
        case .wifi: (.network, "wifi", .blue, "wifi wireless 와이파이 무선")
        case .cloud: (.network, "cloud.fill", .sky, "cloud 원격")
        case .browser: (.network, "safari.fill", .blue, "safari chrome browser web 사파리 크롬")
        case .link: (.network, "link", .indigo, "url link 주소")
        case .antenna: (.network, "antenna.radiowaves.left.and.right", .green, "antenna radio broadcast 송신 안테나")
        case .signal: (.network, "cellularbars", .gold, "signal cellular lte 5g")
        case .router: (.network, "wifi.router.fill", .mint, "router wifi 라우터")
        case .ethernet: (.network, "cable.connector.horizontal", .orange, "ethernet lan 유선")
        case .upload: (.network, "icloud.and.arrow.up.fill", .violet, "cloud push upload icloud 올리기")
        case .download: (.network, "icloud.and.arrow.down.fill", .green, "cloud pull download icloud 받기")
        case .cloudSync: (.network, "arrow.triangle.2.circlepath.icloud.fill", .blue, "sync cloud backup 백업")
        case .hosting: (.network, "globe.americas.fill", .mint, "hosting dns domain 도메인")
        case .remote: (.network, "dot.radiowaves.left.and.right", .pink, "ssh remote 원격접속")
        case .tunnel: (.network, "personalhotspot", .green, "hotspot tunnel 터널")
        case .vpn: (.network, "lock.shield.fill", .indigo, "proxy tunnel secure 보안 프록시")
        case .speed: (.network, "gauge.with.dots.needle.67percent", .orange, "speed bandwidth 성능 대역폭")
        case .offline: (.network, "wifi.slash", .red, "offline 연결해제")
        case .sftp: (.network, "folder.badge.gearshape", .sky, "sftp ftp smb nas shared 서버")
        case .request: (.network, "paperplane.fill", .violet, "request send http api 전송")
        case .response: (.network, "tray.and.arrow.down.fill", .gold, "response inbox api 수신")

        case .folder: (.files, "folder.fill", .sky, "folder directory 작업경로 디렉터리")
        case .file: (.files, "doc.fill", .sky, "file")
        case .document: (.files, "doc.text.fill", .blue, "document text 텍스트")
        case .archive: (.files, "archivebox.fill", .orange, "archive box 보관")
        case .book: (.files, "book.fill", .green, "reader readive ebook epub 도서 읽기 리디북")
        case .library: (.files, "books.vertical.fill", .violet, "library books bookmanager 북매니저 도서")
        case .clipboard: (.files, "clipboard.fill", .mint, "clipboard copy 복사")
        case .search: (.files, "magnifyingglass", .sky, "find search 찾기")
        case .trash: (.files, "trash.fill", .pink, "delete clean remove 삭제 휴지통")
        case .database: (.files, "cylinder.split.1x2.fill", .blue, "database db sql sqlite postgres mysql 저장소")
        case .dataTable: (.files, "tablecells.fill", .green, "table spreadsheet csv 엑셀 표")
        case .backup: (.files, "externaldrive.badge.timemachine", .indigo, "backup time machine 복원")
        case .zip: (.files, "doc.zipper", .gold, "zip unzip gzip tar 압축해제")
        case .logs: (.files, "list.bullet.rectangle.fill", .mint, "log console 기록 출력")
        case .duplicate: (.files, "doc.on.doc.fill", .violet, "copy duplicate 복사")
        case .save: (.files, "internaldrive.fill", .blue, "save disk 디스크")
        case .openFolder: (.files, "folder.badge.plus", .gold, "mkdir create 만들기")
        case .sendFile: (.files, "doc.badge.arrow.up.fill", .sky, "export share 공유 파일")
        case .pdf: (.files, "doc.richtext.fill", .red, "문서 전자책")
        case .scan: (.files, "doc.viewfinder", .orange, "scan ocr 문서인식")
        case .qr: (.files, "qrcode", .silver, "qr code expo 큐알")
        case .barcode: (.files, "barcode", .mint, "barcode code")
        case .list: (.files, "list.bullet.indent", .pink, "list 리스트")
        case .layers: (.files, "square.3.layers.3d.down.right", .indigo, "layers stack schema 레이어")

        case .play: (.actions, "play.fill", .green, "play run start launch 시작")
        case .stop: (.actions, "stop.fill", .red, "stop 정지 종료")
        case .pause: (.actions, "pause.fill", .gold, "pause")
        case .restart: (.actions, "arrow.clockwise", .blue, "restart reload refresh 다시실행 새로고침")
        case .sync: (.actions, "arrow.triangle.2.circlepath", .green, "sync update 갱신")
        case .bolt: (.actions, "bolt.fill", .gold, "quick fast 전력")
        case .timer: (.actions, "timer", .mint, "timer 시간")
        case .sparkles: (.actions, "sparkles", .violet, "automate ai magic 자동 인공지능")
        case .repeatTask: (.actions, "repeat", .indigo, "repeat loop 루프")
        case .shuffle: (.actions, "shuffle", .pink, "shuffle random 섞기")
        case .runAll: (.actions, "play.rectangle.on.rectangle.fill", .green, "run batch play 전체실행")
        case .fastForward: (.actions, "forward.fill", .sky, "forward skip 다음")
        case .power: (.actions, "power", .red, "power shutdown 종료")
        case .sleep: (.actions, "moon.zzz.fill", .indigo, "sleep 대기 절전")
        case .wake: (.actions, "sun.max.fill", .gold, "wake 해 아침")
        case .clock: (.actions, "clock.fill", .blue, "clock time 시간")
        case .alarm: (.actions, "alarm.fill", .orange, "alarm schedule 예약")
        case .calendar: (.actions, "calendar", .orange, "date calendar 날짜 스케줄 캘린더")
        case .hourglass: (.actions, "hourglass", .violet, "wait timeout 시간제한")
        case .history: (.actions, "clock.arrow.circlepath", .silver, "history restore 이력 복구")
        case .automation: (.actions, "wand.and.stars", .pink, "automation script 매크로")
        case .steps: (.actions, "arrow.triangle.swap", .mint, "switch swap toggle 바꾸기")
        case .queue: (.actions, "text.line.first.and.arrowtriangle.forward", .sky, "queue 순서 작업")
        case .target: (.actions, "scope", .coral, "target aim 타깃")

        case .settings: (.settings, "gearshape.fill", .indigo, "settings config preferences 구성 환경설정")
        case .sliders: (.settings, "slider.horizontal.3", .blue, "env environment config 설정 조절 미리보기")
        case .toggle: (.settings, "switch.2", .green, "toggle on off mode flag 유료 무료 전환")
        case .filter: (.settings, "line.3.horizontal.decrease.circle.fill", .mint, "filter 정렬")
        case .key: (.settings, "key.fill", .gold, "key ssh token api 인증 토큰")
        case .lock: (.settings, "lock.fill", .orange, "lock secure 보안")
        case .unlock: (.settings, "lock.open.fill", .green, "unlock open")
        case .shield: (.settings, "shield.fill", .blue, "shield privacy 보안")
        case .fingerprint: (.settings, "touchid", .pink, "touchid auth 인증")
        case .face: (.settings, "faceid", .sky, "faceid auth 페이스")
        case .password: (.settings, "ellipsis.rectangle.fill", .violet, "password secret 암호")
        case .signature: (.settings, "signature", .silver, "signing signature code signing 인증서")
        case .certificate: (.settings, "checkmark.seal.fill", .mint, "certificate verified profile 검증")
        case .hidden: (.settings, "eye.slash.fill", .coral, "hidden hide private 비공개")
        case .preview: (.settings, "eye.fill", .indigo, "preview view visibility 보기")
        case .firewall: (.settings, "flame.fill", .red, "firewall fire 불꽃")
        case .toolsGear: (.settings, "gearshape.2.fill", .sky, "system service 데몬 설정")
        case .repair: (.settings, "wrench.adjustable.fill", .orange, "wrench repair 수리")
        case .diagnostics: (.settings, "stethoscope", .mint, "health doctor check 상태")
        case .performance: (.settings, "waveform.path.ecg", .green, "monitor health performance 상태 성능")
        case .brightness: (.settings, "lightbulb.fill", .gold, "idea light 아이디어 밝기")
        case .darkMode: (.settings, "circle.lefthalf.filled", .silver, "dark theme light 테마")
        case .locale: (.settings, "character.bubble.fill", .blue, "locale language translation 번역")
        case .accessibility: (.settings, "accessibility.fill", .violet, "accessibility 접근성")

        case .user: (.accounts, "person.fill", .sky, "user account profile 유저 프로필 계정")
        case .team: (.accounts, "person.2.fill", .indigo, "team members group 그룹 멤버")
        case .admin: (.accounts, "person.badge.key.fill", .orange, "admin login root 권한")
        case .login: (.accounts, "door.left.hand.open", .green, "login signin 접속")
        case .logout: (.accounts, "rectangle.portrait.and.arrow.forward", .red, "logout signout")
        case .premium: (.accounts, "crown.fill", .gold, "premium paid pro vip 유료 구독 결제 왕관")
        case .free: (.accounts, "gift.fill", .pink, "free trial gift 체험 선물")
        case .trial: (.accounts, "ticket.fill", .violet, "trial pass coupon 이용권 쿠폰 티켓 구독")
        case .expired: (.accounts, "calendar.badge.exclamationmark", .coral, "expired subscription 구독 기한")
        case .store: (.accounts, "storefront.fill", .blue, "shop store market 상점 마켓")
        case .payment: (.accounts, "creditcard.fill", .mint, "payment billing card inapp 구매 카드")
        case .subscription: (.accounts, "dollarsign.arrow.circlepath", .green, "subscription recurring 구독 결제")
        case .cash: (.accounts, "banknote.fill", .green, "cash money 돈 지폐")
        case .dollar: (.accounts, "dollarsign.circle.fill", .gold, "dollar price usd 가격")
        case .won: (.accounts, "wonsign.circle.fill", .orange, "won krw 가격")
        case .wallet: (.accounts, "wallet.pass.fill", .indigo, "wallet pass 패스")
        case .bank: (.accounts, "building.columns.fill", .silver, "bank finance 금융")
        case .cart: (.accounts, "cart.fill", .blue, "cart shopping 쇼핑 구매")
        case .purchase: (.accounts, "bag.fill", .pink, "purchase shop shopping 쇼핑백")
        case .discount: (.accounts, "percent", .mint, "percent sale 퍼센트")
        case .reward: (.accounts, "medal.fill", .gold, "reward prize 리워드 메달")
        case .ads: (.accounts, "megaphone.fill", .coral, "ads admob marketing 홍보 마케팅")
        case .receipt: (.accounts, "doc.plaintext.fill", .sky, "receipt invoice 주문 매출")
        case .membership: (.accounts, "person.crop.circle.badge.checkmark", .violet, "membership member auth 계정")

        case .game: (.media, "gamecontroller.fill", .indigo, "game play 컨트롤러")
        case .music: (.media, "music.note", .pink, "audio sound music 노래")
        case .photo: (.media, "photo.fill", .green, "image png jpg 그림 이미지")
        case .film: (.media, "film.fill", .violet, "video film movie 동영상")
        case .palette: (.media, "paintpalette.fill", .pink, "palette color design 색상")
        case .camera: (.media, "camera.fill", .sky, "camera capture 촬영")
        case .video: (.media, "video.fill", .orange, "video record 녹화")
        case .audio: (.media, "waveform", .mint, "audio waveform wave 소리 파형")
        case .microphone: (.media, "mic.fill", .red, "microphone voice 녹음")
        case .volume: (.media, "speaker.wave.3.fill", .green, "volume speaker 소리 음량")
        case .mute: (.media, "speaker.slash.fill", .silver, "mute silent")
        case .radio: (.media, "radio.fill", .gold, "radio wadio 방송")
        case .podcast: (.media, "dot.radiowaves.right", .violet, "podcast stream 스트리밍")
        case .playlist: (.media, "music.note.list", .indigo, "playlist music 플레이리스트")
        case .record: (.media, "record.circle.fill", .red, "record capture 녹음")
        case .clapper: (.media, "film.stack.fill", .blue, "videos movie collection")
        case .capture: (.media, "viewfinder", .sky, "screenshot capture 스크린샷")
        case .crop: (.media, "crop", .orange, "crop trim 편집")
        case .resize: (.media, "arrow.up.left.and.arrow.down.right", .mint, "resize scale 확대")
        case .brush: (.media, "paintbrush.fill", .coral, "paint brush 그리기")
        case .pen: (.media, "pencil.tip", .gold, "pen pencil 연필")
        case .text: (.media, "textformat", .silver, "text font typography 글꼴 폰트")
        case .art: (.media, "photo.on.rectangle.angled", .blue, "images gallery 갤러리 이미지")
        case .scissors: (.media, "scissors", .pink, "scissors cut 편집")

        case .chart: (.work, "chart.bar.fill", .indigo, "analytics graph report 차트 통계")
        case .pie: (.work, "chart.pie.fill", .orange, "chart pie 통계 분석")
        case .trend: (.work, "chart.line.uptrend.xyaxis", .green, "trend growth line 그래프 성과")
        case .report: (.work, "chart.xyaxis.line", .sky, "report chart 통계")
        case .task: (.work, "checklist", .mint, "todo task check 체크리스트")
        case .briefcase: (.work, "briefcase.fill", .gold, "work business 가방")
        case .note: (.work, "note.text", .gold, "note memo 기록")
        case .pin: (.work, "pin.fill", .red, "pin 핀 즐겨찾기")
        case .flag: (.work, "flag.fill", .coral, "flag mark 표시")
        case .bookmark: (.work, "bookmark.fill", .blue, "bookmark favorite 즐겨찾기")
        case .mail: (.work, "envelope.fill", .sky, "email mail 메일")
        case .inbox: (.work, "tray.full.fill", .violet, "inbox tray 받은편지")
        case .chat: (.work, "bubble.left.and.bubble.right.fill", .pink, "chat conversation message 대화")
        case .message: (.work, "message.fill", .green, "message sms 문자")
        case .call: (.work, "phone.fill", .mint, "call phone 전화")
        case .notification: (.work, "bell.fill", .gold, "notification alert 종")
        case .bellOff: (.work, "bell.slash.fill", .silver, "mute silent 방해금지")
        case .broadcast: (.work, "speaker.wave.2.bubble.left.fill", .orange, "voice announcement 안내")
        case .location: (.work, "mappin.and.ellipse", .red, "location gps 지도 경로")
        case .map: (.work, "map.fill", .blue, "map route 경로")
        case .compass: (.work, "location.north.fill", .indigo, "navigation 위치 나침반")
        case .building: (.work, "building.2.fill", .violet, "office building 건물")
        case .home: (.work, "house.fill", .orange, "home house 집")
        case .education: (.work, "graduationcap.fill", .mint, "school education 강의 공부")

        case .star: (.markers, "star.fill", .gold, "star favorite 즐겨찾기")
        case .heart: (.markers, "heart.fill", .pink, "love like 좋아요")
        case .success: (.markers, "checkmark.circle.fill", .green, "success ok done 완료 확인")
        case .error: (.markers, "xmark.circle.fill", .red, "error fail failure 실패 취소")
        case .warning: (.markers, "exclamationmark.triangle.fill", .orange, "warning alert 주의")
        case .info: (.markers, "info.circle.fill", .blue, "help info 도움말")
        case .question: (.markers, "questionmark.circle.fill", .violet, "help question 물음표")
        case .badge: (.markers, "rosette", .coral, "badge check 표시")
        case .trophy: (.markers, "trophy.fill", .gold, "trophy win 승리")
        case .diamond: (.markers, "diamond.fill", .sky, "diamond shape 마름모")
        case .hexagon: (.markers, "hexagon.fill", .indigo, "hexagon shape")
        case .puzzle: (.markers, "puzzlepiece.fill", .mint, "puzzle plugin extension 플러그인 확장")
        case .leaf: (.markers, "leaf.fill", .green, "leaf eco 자연")
        case .paw: (.markers, "pawprint.fill", .orange, "pet animal 반려동물")
        case .tortoise: (.markers, "tortoise.fill", .mint, "turtle slow 느림")
        case .hare: (.markers, "hare.fill", .pink, "rabbit fast 빠름")
        case .fish: (.markers, "fish.fill", .sky, "fish")
        case .bird: (.markers, "bird.fill", .blue, "bird")
        case .mountain: (.markers, "mountain.2.fill", .violet, "mountain")
        case .car: (.markers, "car.fill", .coral, "car drive 운전")
        case .bicycle: (.markers, "bicycle", .green, "bike bicycle")
        case .train: (.markers, "tram.fill", .indigo, "train tram 지하철")
        case .coffee: (.markers, "cup.and.saucer.fill", .orange, "coffee cafe java 자바 휴식")
        case .moon: (.markers, "moon.stars.fill", .violet, "night moon 달")
        }
    }

    fileprivate var searchTerms: (names: [String], words: [String]) {
        let info = details
        let names = [rawValue.lowercased()] + AppLanguage.allCases.map { name(in: $0).lowercased() }
        let words = (names + [info.symbol, info.aliases]).joined(separator: " ")
            .lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return (names, words)
    }
}

public struct IconSection: Identifiable, Sendable {
    public let category: IconCategory?
    public let icons: [CommandIcon]
    public var id: IconCategory? { category }

    public static let all: [IconSection] = {
        let groups = Dictionary(grouping: CommandIcon.allCases, by: \.category)
        return IconCategory.allCases.compactMap { category in
            groups[category].map { IconSection(category: category, icons: $0) }
        }
    }()

    private static let index = Dictionary(uniqueKeysWithValues: CommandIcon.allCases.map { ($0, $0.searchTerms) })

    public static func matching(_ query: String, in category: IconCategory? = nil) -> [IconSection] {
        let sections = category.map { category in all.filter { $0.category == category } } ?? all
        let words = query.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard !words.isEmpty else { return sections }
        let phrase = words.joined(separator: " ")

        // Keep direct names ahead of aliases, then show substring matches in catalog order.
        var names = [CommandIcon]()
        var exact = [CommandIcon]()
        var partial = [CommandIcon]()
        for section in sections {
            for icon in section.icons {
                guard let terms = index[icon], words.allSatisfy({ word in terms.words.contains { $0.contains(word) } }) else { continue }
                if terms.names.contains(phrase) {
                    names.append(icon)
                } else if words.allSatisfy({ word in terms.words.contains(String(word)) }) {
                    exact.append(icon)
                } else {
                    partial.append(icon)
                }
            }
        }
        let results = names + exact + partial
        return results.isEmpty ? [] : [IconSection(category: nil, icons: results)]
    }
}
