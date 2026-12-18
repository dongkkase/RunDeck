import Foundation

public enum IconTint: String, CaseIterable, Codable, Sendable {
    case red, coral, orange, gold, green, mint, sky, blue, indigo, violet, pink, silver

    public var name: String {
        switch self {
        case .red: "빨강"
        case .coral: "산호색"
        case .orange: "주황"
        case .gold: "노랑"
        case .green: "초록"
        case .mint: "민트"
        case .sky: "하늘색"
        case .blue: "파랑"
        case .indigo: "남색"
        case .violet: "보라"
        case .pink: "분홍"
        case .silver: "은색"
        }
    }
}

public enum IconCategory: String, CaseIterable, Sendable {
    case development = "개발 및 빌드"
    case devices = "기기 및 연결"
    case network = "서버 및 네트워크"
    case files = "파일 및 데이터"
    case actions = "실행 및 자동화"
    case settings = "설정 및 보안"
    case accounts = "계정 및 결제"
    case media = "미디어 및 디자인"
    case work = "업무 및 소통"
    case markers = "상태 및 기호"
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
    public var name: String { details.name }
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

    private var details: (category: IconCategory, symbol: String, name: String, tint: IconTint, aliases: String) {
        switch self {
        case .terminal: (.development, "terminal.fill", "터미널", .indigo, "shell bash zsh command 콘솔 명령어")
        case .build: (.development, "hammer.fill", "빌드", .blue, "build xcode gradle ios android 망치 컴파일")
        case .tests: (.development, "testtube.2", "테스트", .green, "test qa unit 검증 실험")
        case .python: (.development, "chevron.left.forwardslash.chevron.right", "스크립트", .gold, "python code js javascript 파이썬 코드")
        case .branch: (.development, "arrow.triangle.branch", "브랜치", .coral, "git branch 소스 버전 분기")
        case .swift: (.development, "swift", "Swift", .orange, "iOS macOS 스위프트")
        case .bug: (.development, "ladybug.fill", "디버그", .pink, "bug debug 버그 오류")
        case .package: (.development, "shippingbox.fill", "패키지", .gold, "package npm yarn node dependencies 모듈 상자")
        case .deploy: (.development, "arrow.up.circle.fill", "배포", .green, "deploy release publish upload 출시")
        case .tools: (.development, "wrench.and.screwdriver.fill", "도구", .sky, "tools utility 수리 공구")
        case .cpu: (.development, "cpu", "프로세서", .mint, "cpu chip 하드웨어 칩")
        case .app: (.development, "app.dashed", "앱", .pink, "app application 프로그램")
        case .json: (.development, "curlybraces", "JSON", .blue, "config code 중괄호 설정")
        case .editor: (.development, "pencil.and.outline", "편집기", .violet, "editor ide vscode 작성 코드")
        case .merge: (.development, "arrow.triangle.merge", "병합", .green, "git merge 머지")
        case .tag: (.development, "tag.fill", "태그", .orange, "git tag version 버전 릴리스")
        case .container: (.development, "cube.fill", "컨테이너", .sky, "docker container compose 도커 큐브")
        case .pipeline: (.development, "point.3.connected.trianglepath.dotted", "파이프라인", .pink, "ci cd pipeline workflow git 자동 배포")
        case .archiveBuild: (.development, "shippingbox.and.arrow.backward.fill", "롤백", .indigo, "rollback revert 되돌리기 복구")
        case .install: (.development, "square.and.arrow.down.fill", "설치", .green, "install download 앱 다운로드")
        case .testFlight: (.development, "airplane", "테스트플라이트", .blue, "testflight beta ios 비행기")
        case .experiment: (.development, "flask.fill", "실험", .mint, "lab test beta 플라스크")
        case .commandKey: (.development, "command", "단축키", .silver, "command hotkey keyboard shortcuts 커맨드")
        case .project: (.development, "square.stack.3d.up.fill", "프로젝트", .gold, "project stack layers 스택 레이어")

        case .mac: (.devices, "desktopcomputer", "Mac", .violet, "desktop macos 맥 데스크톱")
        case .laptop: (.devices, "laptopcomputer", "노트북", .sky, "macbook laptop 맥북")
        case .phone: (.devices, "iphone", "휴대폰", .mint, "iphone ios mobile device 아이폰 실기기")
        case .tablet: (.devices, "ipad", "태블릿", .indigo, "ipad ios tablet 아이패드 실기기")
        case .watch: (.devices, "applewatch", "워치", .gold, "applewatch watchos 시계")
        case .tv: (.devices, "tv", "TV", .coral, "television tvos 애플티비 화면")
        case .android: (.devices, "candybarphone", "안드로이드", .green, "android adb pixel galaxy apk 갤럭시 실기기")
        case .simulator: (.devices, "ipad.and.iphone", "시뮬레이터", .blue, "simulator emulator ios android 에뮬레이터")
        case .apple: (.devices, "apple.logo", "Apple", .silver, "mac ios 애플")
        case .display: (.devices, "display.2", "듀얼모니터", .sky, "monitor screens 디스플레이 화면")
        case .screenShare: (.devices, "rectangle.on.rectangle.angled", "화면공유", .violet, "screen share mirror 미러링")
        case .vision: (.devices, "visionpro.fill", "비전프로", .indigo, "visionos vr headset 헤드셋")
        case .keyboard: (.devices, "keyboard.fill", "키보드", .mint, "keyboard key input 입력")
        case .mouse: (.devices, "computermouse.fill", "마우스", .orange, "mouse pointer 포인터")
        case .printer: (.devices, "printer.fill", "프린터", .silver, "printer print 인쇄")
        case .headphones: (.devices, "headphones", "헤드폰", .pink, "headphones headset 오디오")
        case .earbuds: (.devices, "airpodspro", "이어폰", .sky, "airpods bluetooth 에어팟")
        case .speaker: (.devices, "hifispeaker.fill", "스피커", .gold, "speaker audio sound 사운드")
        case .cable: (.devices, "cable.connector", "케이블", .blue, "cable usb 연결")
        case .memory: (.devices, "memorychip.fill", "메모리", .green, "memory ram 램")
        case .battery: (.devices, "battery.75", "배터리", .green, "battery power 전원")
        case .charger: (.devices, "powerplug.fill", "충전기", .orange, "plug charger power 전원 플러그")
        case .flashDrive: (.devices, "externaldrive.connected.to.line.below.fill", "외장장치", .violet, "usb 외장 디스크 저장장치")
        case .sdCard: (.devices, "sdcard.fill", "메모리카드", .coral, "sd card 카메라")

        case .server: (.network, "server.rack", "서버", .orange, "backend server api localhost 백엔드")
        case .drive: (.network, "externaldrive.fill", "드라이브", .blue, "disk drive storage 디스크 용량")
        case .globe: (.network, "globe", "웹", .blue, "web world www 지구")
        case .network: (.network, "network", "네트워크", .mint, "network internet 인터넷")
        case .wifi: (.network, "wifi", "Wi-Fi", .blue, "wifi wireless 와이파이 무선")
        case .cloud: (.network, "cloud.fill", "클라우드", .sky, "cloud 원격")
        case .browser: (.network, "safari.fill", "브라우저", .blue, "safari chrome browser web 사파리 크롬")
        case .link: (.network, "link", "링크", .indigo, "url link 주소")
        case .antenna: (.network, "antenna.radiowaves.left.and.right", "통신", .green, "antenna radio broadcast 송신 안테나")
        case .signal: (.network, "cellularbars", "신호", .gold, "signal cellular lte 5g")
        case .router: (.network, "wifi.router.fill", "공유기", .mint, "router wifi 라우터")
        case .ethernet: (.network, "cable.connector.horizontal", "이더넷", .orange, "ethernet lan 유선")
        case .upload: (.network, "icloud.and.arrow.up.fill", "업로드", .violet, "cloud push upload icloud 올리기")
        case .download: (.network, "icloud.and.arrow.down.fill", "다운로드", .green, "cloud pull download icloud 받기")
        case .cloudSync: (.network, "arrow.triangle.2.circlepath.icloud.fill", "클라우드동기화", .blue, "sync cloud backup 백업")
        case .hosting: (.network, "globe.americas.fill", "호스팅", .mint, "hosting dns domain 도메인")
        case .remote: (.network, "dot.radiowaves.left.and.right", "원격", .pink, "ssh remote 원격접속")
        case .tunnel: (.network, "personalhotspot", "핫스팟", .green, "hotspot tunnel 터널")
        case .vpn: (.network, "lock.shield.fill", "VPN", .indigo, "proxy tunnel secure 보안 프록시")
        case .speed: (.network, "gauge.with.dots.needle.67percent", "속도", .orange, "speed bandwidth 성능 대역폭")
        case .offline: (.network, "wifi.slash", "오프라인", .red, "offline 연결해제")
        case .sftp: (.network, "folder.badge.gearshape", "공유폴더", .sky, "sftp ftp smb nas shared 서버")
        case .request: (.network, "paperplane.fill", "요청", .violet, "request send http api 전송")
        case .response: (.network, "tray.and.arrow.down.fill", "응답", .gold, "response inbox api 수신")

        case .folder: (.files, "folder.fill", "폴더", .sky, "folder directory 작업경로 디렉터리")
        case .file: (.files, "doc.fill", "파일", .sky, "file")
        case .document: (.files, "doc.text.fill", "문서", .blue, "document text 텍스트")
        case .archive: (.files, "archivebox.fill", "보관함", .orange, "archive box 보관")
        case .book: (.files, "book.fill", "책", .green, "reader readive ebook epub 도서 읽기 리디북")
        case .library: (.files, "books.vertical.fill", "서재", .violet, "library books bookmanager 북매니저 도서")
        case .clipboard: (.files, "clipboard.fill", "클립보드", .mint, "clipboard copy 복사")
        case .search: (.files, "magnifyingglass", "검색", .sky, "find search 찾기")
        case .trash: (.files, "trash.fill", "정리", .pink, "delete clean remove 삭제 휴지통")
        case .database: (.files, "cylinder.split.1x2.fill", "데이터베이스", .blue, "database db sql sqlite postgres mysql 저장소")
        case .dataTable: (.files, "tablecells.fill", "테이블", .green, "table spreadsheet csv 엑셀 표")
        case .backup: (.files, "externaldrive.badge.timemachine", "백업", .indigo, "backup time machine 복원")
        case .zip: (.files, "doc.zipper", "압축", .gold, "zip unzip gzip tar 압축해제")
        case .logs: (.files, "list.bullet.rectangle.fill", "로그", .mint, "log console 기록 출력")
        case .duplicate: (.files, "doc.on.doc.fill", "복제", .violet, "copy duplicate 복사")
        case .save: (.files, "internaldrive.fill", "저장", .blue, "save disk 디스크")
        case .openFolder: (.files, "folder.badge.plus", "새폴더", .gold, "mkdir create 만들기")
        case .sendFile: (.files, "doc.badge.arrow.up.fill", "내보내기", .sky, "export share 공유 파일")
        case .pdf: (.files, "doc.richtext.fill", "PDF", .red, "문서 전자책")
        case .scan: (.files, "doc.viewfinder", "스캔", .orange, "scan ocr 문서인식")
        case .qr: (.files, "qrcode", "QR코드", .silver, "qr code expo 큐알")
        case .barcode: (.files, "barcode", "바코드", .mint, "barcode code")
        case .list: (.files, "list.bullet.indent", "목록", .pink, "list 리스트")
        case .layers: (.files, "square.3.layers.3d.down.right", "데이터계층", .indigo, "layers stack schema 레이어")

        case .play: (.actions, "play.fill", "실행", .green, "play run start launch 시작")
        case .stop: (.actions, "stop.fill", "중지", .red, "stop 정지 종료")
        case .pause: (.actions, "pause.fill", "일시정지", .gold, "pause")
        case .restart: (.actions, "arrow.clockwise", "재시작", .blue, "restart reload refresh 다시실행 새로고침")
        case .sync: (.actions, "arrow.triangle.2.circlepath", "동기화", .green, "sync update 갱신")
        case .bolt: (.actions, "bolt.fill", "번개", .gold, "quick fast 전력")
        case .timer: (.actions, "timer", "타이머", .mint, "timer 시간")
        case .sparkles: (.actions, "sparkles", "자동화", .violet, "automate ai magic 자동 인공지능")
        case .repeatTask: (.actions, "repeat", "반복", .indigo, "repeat loop 루프")
        case .shuffle: (.actions, "shuffle", "무작위", .pink, "shuffle random 섞기")
        case .runAll: (.actions, "play.rectangle.on.rectangle.fill", "일괄실행", .green, "run batch play 전체실행")
        case .fastForward: (.actions, "forward.fill", "빨리감기", .sky, "forward skip 다음")
        case .power: (.actions, "power", "전원", .red, "power shutdown 종료")
        case .sleep: (.actions, "moon.zzz.fill", "잠자기", .indigo, "sleep 대기 절전")
        case .wake: (.actions, "sun.max.fill", "깨우기", .gold, "wake 해 아침")
        case .clock: (.actions, "clock.fill", "시계", .blue, "clock time 시간")
        case .alarm: (.actions, "alarm.fill", "알람", .orange, "alarm schedule 예약")
        case .calendar: (.actions, "calendar", "일정", .orange, "date calendar 날짜 스케줄 캘린더")
        case .hourglass: (.actions, "hourglass", "대기", .violet, "wait timeout 시간제한")
        case .history: (.actions, "clock.arrow.circlepath", "기록", .silver, "history restore 이력 복구")
        case .automation: (.actions, "wand.and.stars", "마법봉", .pink, "automation script 매크로")
        case .steps: (.actions, "arrow.triangle.swap", "전환", .mint, "switch swap toggle 바꾸기")
        case .queue: (.actions, "text.line.first.and.arrowtriangle.forward", "대기열", .sky, "queue 순서 작업")
        case .target: (.actions, "scope", "대상", .coral, "target aim 타깃")

        case .settings: (.settings, "gearshape.fill", "설정", .indigo, "settings config preferences 구성 환경설정")
        case .sliders: (.settings, "slider.horizontal.3", "환경변수", .blue, "env environment config 설정 조절 미리보기")
        case .toggle: (.settings, "switch.2", "스위치", .green, "toggle on off mode flag 유료 무료 전환")
        case .filter: (.settings, "line.3.horizontal.decrease.circle.fill", "필터", .mint, "filter 정렬")
        case .key: (.settings, "key.fill", "키", .gold, "key ssh token api 인증 토큰")
        case .lock: (.settings, "lock.fill", "잠금", .orange, "lock secure 보안")
        case .unlock: (.settings, "lock.open.fill", "잠금해제", .green, "unlock open")
        case .shield: (.settings, "shield.fill", "보호", .blue, "shield privacy 보안")
        case .fingerprint: (.settings, "touchid", "지문", .pink, "touchid auth 인증")
        case .face: (.settings, "faceid", "얼굴인증", .sky, "faceid auth 페이스")
        case .password: (.settings, "ellipsis.rectangle.fill", "비밀번호", .violet, "password secret 암호")
        case .signature: (.settings, "signature", "서명", .silver, "signing signature code signing 인증서")
        case .certificate: (.settings, "checkmark.seal.fill", "인증서", .mint, "certificate verified profile 검증")
        case .hidden: (.settings, "eye.slash.fill", "숨김", .coral, "hidden hide private 비공개")
        case .preview: (.settings, "eye.fill", "미리보기", .indigo, "preview view visibility 보기")
        case .firewall: (.settings, "flame.fill", "방화벽", .red, "firewall fire 불꽃")
        case .toolsGear: (.settings, "gearshape.2.fill", "시스템", .sky, "system service 데몬 설정")
        case .repair: (.settings, "wrench.adjustable.fill", "조정", .orange, "wrench repair 수리")
        case .diagnostics: (.settings, "stethoscope", "진단", .mint, "health doctor check 상태")
        case .performance: (.settings, "waveform.path.ecg", "모니터링", .green, "monitor health performance 상태 성능")
        case .brightness: (.settings, "lightbulb.fill", "전구", .gold, "idea light 아이디어 밝기")
        case .darkMode: (.settings, "circle.lefthalf.filled", "다크모드", .silver, "dark theme light 테마")
        case .locale: (.settings, "character.bubble.fill", "언어", .blue, "locale language translation 번역")
        case .accessibility: (.settings, "accessibility.fill", "손쉬운사용", .violet, "accessibility 접근성")

        case .user: (.accounts, "person.fill", "사용자", .sky, "user account profile 유저 프로필 계정")
        case .team: (.accounts, "person.2.fill", "팀", .indigo, "team members group 그룹 멤버")
        case .admin: (.accounts, "person.badge.key.fill", "관리자", .orange, "admin login root 권한")
        case .login: (.accounts, "door.left.hand.open", "로그인", .green, "login signin 접속")
        case .logout: (.accounts, "rectangle.portrait.and.arrow.forward", "로그아웃", .red, "logout signout")
        case .premium: (.accounts, "crown.fill", "프리미엄", .gold, "premium paid pro vip 유료 구독 결제 왕관")
        case .free: (.accounts, "gift.fill", "무료", .pink, "free trial gift 체험 선물")
        case .trial: (.accounts, "ticket.fill", "체험판", .violet, "trial pass coupon 이용권 쿠폰 티켓 구독")
        case .expired: (.accounts, "calendar.badge.exclamationmark", "만료", .coral, "expired subscription 구독 기한")
        case .store: (.accounts, "storefront.fill", "스토어", .blue, "shop store market 상점 마켓")
        case .payment: (.accounts, "creditcard.fill", "결제", .mint, "payment billing card inapp 구매 카드")
        case .subscription: (.accounts, "dollarsign.arrow.circlepath", "정기결제", .green, "subscription recurring 구독 결제")
        case .cash: (.accounts, "banknote.fill", "현금", .green, "cash money 돈 지폐")
        case .dollar: (.accounts, "dollarsign.circle.fill", "달러", .gold, "dollar price usd 가격")
        case .won: (.accounts, "wonsign.circle.fill", "원화", .orange, "won krw 가격")
        case .wallet: (.accounts, "wallet.pass.fill", "지갑", .indigo, "wallet pass 패스")
        case .bank: (.accounts, "building.columns.fill", "은행", .silver, "bank finance 금융")
        case .cart: (.accounts, "cart.fill", "장바구니", .blue, "cart shopping 쇼핑 구매")
        case .purchase: (.accounts, "bag.fill", "구매", .pink, "purchase shop shopping 쇼핑백")
        case .discount: (.accounts, "percent", "할인", .mint, "percent sale 퍼센트")
        case .reward: (.accounts, "medal.fill", "보상", .gold, "reward prize 리워드 메달")
        case .ads: (.accounts, "megaphone.fill", "광고", .coral, "ads admob marketing 홍보 마케팅")
        case .receipt: (.accounts, "doc.plaintext.fill", "영수증", .sky, "receipt invoice 주문 매출")
        case .membership: (.accounts, "person.crop.circle.badge.checkmark", "회원", .violet, "membership member auth 계정")

        case .game: (.media, "gamecontroller.fill", "게임", .indigo, "game play 컨트롤러")
        case .music: (.media, "music.note", "음악", .pink, "audio sound music 노래")
        case .photo: (.media, "photo.fill", "사진", .green, "image png jpg 그림 이미지")
        case .film: (.media, "film.fill", "영상", .violet, "video film movie 동영상")
        case .palette: (.media, "paintpalette.fill", "디자인", .pink, "palette color design 색상")
        case .camera: (.media, "camera.fill", "카메라", .sky, "camera capture 촬영")
        case .video: (.media, "video.fill", "비디오", .orange, "video record 녹화")
        case .audio: (.media, "waveform", "오디오", .mint, "audio waveform wave 소리 파형")
        case .microphone: (.media, "mic.fill", "마이크", .red, "microphone voice 녹음")
        case .volume: (.media, "speaker.wave.3.fill", "볼륨", .green, "volume speaker 소리 음량")
        case .mute: (.media, "speaker.slash.fill", "음소거", .silver, "mute silent")
        case .radio: (.media, "radio.fill", "라디오", .gold, "radio wadio 방송")
        case .podcast: (.media, "dot.radiowaves.right", "팟캐스트", .violet, "podcast stream 스트리밍")
        case .playlist: (.media, "music.note.list", "재생목록", .indigo, "playlist music 플레이리스트")
        case .record: (.media, "record.circle.fill", "녹화", .red, "record capture 녹음")
        case .clapper: (.media, "film.stack.fill", "동영상모음", .blue, "videos movie collection")
        case .capture: (.media, "viewfinder", "화면캡처", .sky, "screenshot capture 스크린샷")
        case .crop: (.media, "crop", "자르기", .orange, "crop trim 편집")
        case .resize: (.media, "arrow.up.left.and.arrow.down.right", "크기조절", .mint, "resize scale 확대")
        case .brush: (.media, "paintbrush.fill", "브러시", .coral, "paint brush 그리기")
        case .pen: (.media, "pencil.tip", "펜", .gold, "pen pencil 연필")
        case .text: (.media, "textformat", "텍스트", .silver, "text font typography 글꼴 폰트")
        case .art: (.media, "photo.on.rectangle.angled", "앨범", .blue, "images gallery 갤러리 이미지")
        case .scissors: (.media, "scissors", "잘라내기", .pink, "scissors cut 편집")

        case .chart: (.work, "chart.bar.fill", "분석", .indigo, "analytics graph report 차트 통계")
        case .pie: (.work, "chart.pie.fill", "비율", .orange, "chart pie 통계 분석")
        case .trend: (.work, "chart.line.uptrend.xyaxis", "추세", .green, "trend growth line 그래프 성과")
        case .report: (.work, "chart.xyaxis.line", "보고서", .sky, "report chart 통계")
        case .task: (.work, "checklist", "할일", .mint, "todo task check 체크리스트")
        case .briefcase: (.work, "briefcase.fill", "업무", .gold, "work business 가방")
        case .note: (.work, "note.text", "메모", .gold, "note memo 기록")
        case .pin: (.work, "pin.fill", "고정", .red, "pin 핀 즐겨찾기")
        case .flag: (.work, "flag.fill", "깃발", .coral, "flag mark 표시")
        case .bookmark: (.work, "bookmark.fill", "북마크", .blue, "bookmark favorite 즐겨찾기")
        case .mail: (.work, "envelope.fill", "이메일", .sky, "email mail 메일")
        case .inbox: (.work, "tray.full.fill", "수신함", .violet, "inbox tray 받은편지")
        case .chat: (.work, "bubble.left.and.bubble.right.fill", "채팅", .pink, "chat conversation message 대화")
        case .message: (.work, "message.fill", "메시지", .green, "message sms 문자")
        case .call: (.work, "phone.fill", "통화", .mint, "call phone 전화")
        case .notification: (.work, "bell.fill", "알림", .gold, "notification alert 종")
        case .bellOff: (.work, "bell.slash.fill", "알림끄기", .silver, "mute silent 방해금지")
        case .broadcast: (.work, "speaker.wave.2.bubble.left.fill", "음성안내", .orange, "voice announcement 안내")
        case .location: (.work, "mappin.and.ellipse", "위치", .red, "location gps 지도 경로")
        case .map: (.work, "map.fill", "지도", .blue, "map route 경로")
        case .compass: (.work, "location.north.fill", "방향", .indigo, "navigation 위치 나침반")
        case .building: (.work, "building.2.fill", "회사", .violet, "office building 건물")
        case .home: (.work, "house.fill", "홈", .orange, "home house 집")
        case .education: (.work, "graduationcap.fill", "학습", .mint, "school education 강의 공부")

        case .star: (.markers, "star.fill", "별", .gold, "star favorite 즐겨찾기")
        case .heart: (.markers, "heart.fill", "하트", .pink, "love like 좋아요")
        case .success: (.markers, "checkmark.circle.fill", "성공", .green, "success ok done 완료 확인")
        case .error: (.markers, "xmark.circle.fill", "오류", .red, "error fail failure 실패 취소")
        case .warning: (.markers, "exclamationmark.triangle.fill", "경고", .orange, "warning alert 주의")
        case .info: (.markers, "info.circle.fill", "정보", .blue, "help info 도움말")
        case .question: (.markers, "questionmark.circle.fill", "질문", .violet, "help question 물음표")
        case .badge: (.markers, "rosette", "배지", .coral, "badge check 표시")
        case .trophy: (.markers, "trophy.fill", "트로피", .gold, "trophy win 승리")
        case .diamond: (.markers, "diamond.fill", "다이아몬드", .sky, "diamond shape 마름모")
        case .hexagon: (.markers, "hexagon.fill", "육각형", .indigo, "hexagon shape")
        case .puzzle: (.markers, "puzzlepiece.fill", "퍼즐", .mint, "puzzle plugin extension 플러그인 확장")
        case .leaf: (.markers, "leaf.fill", "잎사귀", .green, "leaf eco 자연")
        case .paw: (.markers, "pawprint.fill", "발바닥", .orange, "pet animal 반려동물")
        case .tortoise: (.markers, "tortoise.fill", "거북이", .mint, "turtle slow 느림")
        case .hare: (.markers, "hare.fill", "토끼", .pink, "rabbit fast 빠름")
        case .fish: (.markers, "fish.fill", "물고기", .sky, "fish")
        case .bird: (.markers, "bird.fill", "새", .blue, "bird")
        case .mountain: (.markers, "mountain.2.fill", "산", .violet, "mountain")
        case .car: (.markers, "car.fill", "자동차", .coral, "car drive 운전")
        case .bicycle: (.markers, "bicycle", "자전거", .green, "bike bicycle")
        case .train: (.markers, "tram.fill", "기차", .indigo, "train tram 지하철")
        case .coffee: (.markers, "cup.and.saucer.fill", "커피", .orange, "coffee cafe java 자바 휴식")
        case .moon: (.markers, "moon.stars.fill", "밤", .violet, "night moon 달")
        }
    }

    fileprivate var searchTerms: [String] {
        let info = details
        return [info.name, rawValue, info.symbol, info.aliases].joined(separator: " ")
            .lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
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

        // Keep direct names ahead of aliases, then show substring matches in catalog order.
        var names = [CommandIcon]()
        var exact = [CommandIcon]()
        var partial = [CommandIcon]()
        for section in sections {
            for icon in section.icons {
                guard let terms = index[icon], words.allSatisfy({ word in terms.contains { $0.contains(word) } }) else { continue }
                if words.count == 1, terms.prefix(2).contains(String(words[0])) {
                    names.append(icon)
                } else if words.allSatisfy({ word in terms.contains(String(word)) }) {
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
