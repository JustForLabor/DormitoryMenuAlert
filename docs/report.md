# 기숙사 식단 알리미 프로젝트 보고서

Unix Programming 기말 프로젝트. 서울과학기술대학교 생활관 식단표를 받아 터미널에 보여 주고, 정해 둔 시각에 PuTTY 창으로 알려 주는 C 프로그램이다.

## 목차

1. 요약
2. 프로그램 개요
3. 전체 구조
4. 기능별 구현과 system call
   - 4.1 식단 받기 (fetch.c, https.c)
   - 4.2 저장과 다시 받기 판단 (cache.c)
   - 4.3 날짜 계산과 식단표 읽기 (date.c, parse.c)
   - 4.4 설정과 알림 규칙 (config.c, alarm.c)
   - 4.5 상주 모드와 시간 맞춰 깨어나기 (daemon.c)
   - 4.6 알림 표시 (notify.c)
5. 교안과 대응표
6. 교안에 없는 부분
7. 실행 확인 결과
8. 한계와 소감

## 1. 요약

식단 사이트에서 HTML을 받아 학사별(KB, 성림, 수림) 메뉴를 하루, 한 주, 한 달 단위로 출력하고, 사용자가 정한 규칙("내일 아침 메뉴를 매일 21:00에")에 맞춰 PuTTY 창에 알림을 띄운다. 알림은 상주 프로그램(daemon)이 alarm()과 SIGALRM으로 직접 시간을 기다려 보낸다. cron은 쓰지 않았다.

| 항목 | 내용 |
|---|---|
| 언어, 규모 | C, Source/ 아래 .c 11개와 .h 2개, 약 2,000줄 (BearSSL 라이브러리는 별도) |
| 실행 환경 | 학교 서버 comunix (Solaris 11.3), Linux (Docker, WSL Ubuntu) |
| 핵심 system call | fork, pipe, waitpid, dup2, sigaction, sigprocmask, sigsuspend, alarm, kill, setsid, stat, rename 등 |
| 교안과 대응 | 교안 Lecture 2부터 9까지 36개 함수를 사용 (5장 표) |
| 교안에 없는 것 | socket, connect, getaddrinfo, getutxent, realpath, isatty, BearSSL (6장) |

남은 문제는 세 가지다.
- 다음 주 식단은 사이트에 올라오기 전까지 "미등록"이라 월간 보기는 올라온 주까지만 채워진다.
- 학교 서버는 로그인한 터미널이 있어야 알림이 화면에 뜬다. 로그인이 없으면 로그 파일에만 남는다.
- 알림 시각 계산은 학기 기준 식당 시간표에 맞춰 고정돼 있어 방학 시간표는 반영하지 않는다.

## 2. 프로그램 개요

### 2.1 하는 일

식단 사이트(housing.seoultech.ac.kr/livng/dining)는 로그인과 JavaScript 없이 HTML 표로 식단을 준다. 학사는 kb, sunglim, surim 세 가지이고, 주 단위로 POST 요청을 보내면 그 날짜부터 7일 식단이 온다.

```
dorm-menu                 오늘 식단
dorm-menu week            이번 주
dorm-menu month           이번 달
dorm-menu show 내일 점심   한 끼니만
dorm-menu alarm add 내일 아침 21:00 surim
dorm-menu daemon          알림 상주 시작
dorm-menu stop            알림 끝내기
dorm-menu help            사용 설명서
```

알림 규칙은 "오늘 또는 내일", "아침, 점심, 저녁", "HH:MM", "학사" 네 가지를 적는다. 학사는 반드시 적어야 한다. 규칙은 매일 반복된다.

### 2.2 이전 주제와의 차이

이전 학기 주제에 "학생식당 매니저"가 있었다. 이 프로젝트는 실제 학교 사이트에서 식단을 받아 오고, 사용자가 정한 시각에 알려 주는 점이 다르다.

## 3. 전체 구조

```mermaid
flowchart TB
    main["main.c 명령 처리"]
    config["config.c 설정, 실행 파일 위치"]
    alarm["alarm.c 알림 규칙 저장"]
    daemon["daemon.c 상주 모드, 시간 기다리기"]
    notify["notify.c 알림 보내기"]
    cache["cache.c 식단 저장, 다시 받을지 판단"]
    fetch["fetch.c 자식 프로세스로 받기"]
    https["https.c HTTPS 요청"]
    ssl["BearSSL 암호화 통신"]
    parse["parse.c HTML 표 읽기"]
    date["date.c 날짜 계산"]
    display["display.c 화면 출력"]

    main --> config
    main --> alarm
    main --> daemon
    main --> cache
    main --> display
    daemon --> alarm
    daemon --> notify
    daemon --> cache
    notify --> cache
    cache --> fetch
    cache --> parse
    fetch --> https
    https --> ssl
    parse --> date
    cache --> date
```

파일별 역할은 다음과 같다.

| 파일 | 줄 수 | 하는 일 |
|---|---|---|
| main.c | 247 | 명령과 옵션을 읽고 해당 기능을 부른다. help 설명서도 여기에 있다 |
| fetch.c | 104 | fork한 자식이 사이트에서 받아 pipe로 부모에게 넘긴다 |
| https.c | 221 | socket으로 연결하고 BearSSL로 HTTPS POST를 보낸다 |
| cache.c | 185 | 주 단위 HTML을 홈의 저장 폴더에 두고, 다시 받을지 정한다 |
| parse.c | 182 | HTML 표에서 날짜별 아침, 점심, 저녁 메뉴를 뽑는다 |
| date.c | 67 | 이번 주 월요일, 며칠 뒤 같은 날짜 계산 |
| config.c | 164 | 설정 파일 읽기, 실행 파일 위치 찾기 |
| alarm.c | 214 | 알림 규칙을 파일에 저장하고 add, list, del 처리 |
| daemon.c | 284 | 상주 모드. 시그널로 시간을 기다리고 알림을 보낸다 |
| notify.c | 163 | 내가 로그인한 터미널을 찾아 알림을 쓴다 |
| display.c | 25 | 식단을 보기 좋게 출력한다 |
| menu.h, trust_anchor.h | 99, 70 | 공용 선언, 사이트 인증서 검증용 데이터 |

## 4. 기능별 구현과 system call

### 4.1 식단 받기 (fetch.c, https.c)

부모가 pipe()를 만들고 fork()한다. 자식이 사이트에서 HTML을 받아 pipe에 쓰고, 부모는 EOF까지 read()한 뒤 waitpid()로 자식 종료를 확인한다.

자식은 시작하자마자 alarm(30)을 건다. 사이트가 응답하지 않으면 SIGALRM 기본 동작으로 자식만 끝나므로, 상주 모드인 부모는 멈추지 않는다.

```c
/* Source/fetch.c, 자식 프로세스 부분 */
sigemptyset(&none);
sigprocmask(SIG_SETMASK, &none, NULL);   /* 부모가 막아 둔 시그널 해제 */
signal(SIGALRM, SIG_DFL);
alarm(FETCH_TIMEOUT);                    /* 30초 제한 */
close(fd[0]);
_exit(https_post(SITE_HOST, SITE_PATH, form, fd[1]) == 0 ? 0 : 1);
```

https.c는 getaddrinfo()로 주소를 찾고 socket()과 connect()로 연결한 뒤, BearSSL이 암호화한 바이트를 read()와 write()로 주고받는다.

curl을 쓰지 않은 이유가 있다. 학교 서버의 OpenSSL 1.0.1p에는 ECDHE 암호 방식이 없고 식단 사이트는 TLS 1.2에서 ECDHE만 받는다. 서버에서 curl을 돌리면 "(35) SSL protocol error"가 나서, ECDHE를 지원하는 C 라이브러리 BearSSL을 프로젝트에 넣어 같이 빌드했다.

### 4.2 저장과 다시 받기 판단 (cache.c)

한 주 분량 HTML을 `~/.dorm_menu/<학사>-<월요일 날짜>.html`에 저장하고, 조회할 때마다 사이트에 가지 않는다.

- mkdir()로 저장 폴더를 만들고(이미 있으면 EEXIST는 정상으로 본다), stat()의 st_mtime으로 마지막으로 받은 시각을 읽는다.
- 저장은 임시 파일에 open(), write()한 뒤 rename()으로 바꿔치기한다. 쓰는 도중 끊겨도 깨진 파일이 남지 않는다.
- 다시 받는 기준은 다음과 같다.

| 저장된 주의 상태 | 언제 다시 받나 |
|---|---|
| 지난 주이고 7일 모두 등록됨 | 다시 받지 않음 |
| 7일 모두 등록됨 | 마지막으로 받은 지 12시간 뒤 |
| 미등록 날이 있음 | 3시간 뒤 (올라왔는지 확인) |
| 다음 주보다 먼 주 | 요청하지 않고 미등록으로 처리 |

받기에 실패하면 저장본을 경고와 함께 보여 준다. 미등록이던 주가 처음 등록된 것을 보면 published.log에 시각 범위를 적는다. 다음 주 식단이 보통 언제 올라오는지 알아보려고 넣었다.

### 4.3 날짜 계산과 식단표 읽기 (date.c, parse.c)

time(), localtime(), mktime(), strftime()으로 계산한다. mktime()이 범위를 넘는 날짜(32일 등)를 자동으로 다음 달로 바꿔 주므로 "며칠 뒤", "이번 주 월요일" 계산이 짧아진다.

사이트의 표는 날짜 칸에 "16일"처럼 일 숫자만 있다. 연과 월은 요청한 월요일에서 계산하고, 표의 일과 맞지 않으면 파싱 오류로 처리한다. 식단은 "아침 :", "점심 :", "저녁 :" 표시를 기준으로 자른다. 올라오지 않은 날은 칸에 "미등록"만 있다.

### 4.4 설정과 알림 규칙 (config.c, alarm.c)

- 설정 파일 dorm_menurc는 실행 파일과 같은 폴더에 둔다. 상주 모드는 chdir("/")를 하므로, 시작할 때 argv[0]을 realpath()로 절대 경로로 바꿔 두고 그 폴더에서 찾는다. 이름만 입력해 실행하면 PATH를 돌며 access()로 찾는다.
- 홈 폴더는 getenv("HOME")로 찾고, 없으면 getpwuid(getuid())로 찾는다. 둘 다 안 되면 홈 밖에 쓰지 않고 종료한다.
- 알림 규칙은 `~/.dorm_menu/alarms`에 한 줄씩 저장한다(예: `tomorrow breakfast 21:00 surim`). fopen(), fgets()로 읽고, 쓸 때는 임시 파일에 쓴 뒤 rename()한다.
- alarm add나 del을 하면, 상주 모드가 돌고 있을 때 pid 파일로 찾아 kill(pid, SIGHUP)을 보내 규칙을 다시 읽게 한다.

### 4.5 상주 모드와 시간 맞춰 깨어나기 (daemon.c)

이 프로젝트에서 교안 Lecture 8의 내용이 가장 많이 쓰인 부분이다.

#### 터미널에서 떨어지기 (detach)

1. fork()하고 부모는 바로 exit한다.
2. 자식이 setsid()로 새 session을 만들어 제어 터미널과 분리한다. 로그아웃해도 SIGHUP을 받지 않는다.
3. umask(077)로 만드는 파일을 본인만 보게 하고 chdir("/")로 작업 폴더를 옮긴다.
4. open()한 /dev/null과 로그 파일을 dup2()로 표준 입력, 출력, 오류에 연결한다. 이후 printf 출력은 daemon.log에 쌓인다.

pid 파일은 open(O_CREAT | O_EXCL)로 만들어 두 번째 실행을 막고, atexit()로 종료할 때 지운다. 살아 있는지는 kill(pid, 0)으로 확인한다.

#### 시간 기다리기

가장 가까운 규칙 시각까지의 초를 구해 alarm()을 걸고, sigsuspend()로 잔다.

```c
/* Source/daemon.c */
sigaction(SIGALRM, &sa, NULL);           /* 핸들러는 플래그만 바꾼다 */
sigaction(SIGHUP,  &sa, NULL);
sigaction(SIGINT,  &sa, NULL);
sigaction(SIGTERM, &sa, NULL);
sigprocmask(SIG_BLOCK, &block, &old);    /* 평소에는 시그널을 막아 둔다 */

while (!got_quit) {
    ...
    alarm((unsigned)(target - now));     /* 다음 알림 시각까지 */
    while (!got_alarm && !got_quit && !got_reload)
        sigsuspend(&old);                /* 마스크를 풀면서 한 번에 잔다 */
    alarm(0);
    ...
}
```

pause()를 쓰지 않은 이유는 경쟁 상태(race condition) 때문이다. 플래그를 검사한 뒤 pause()를 부르기 전에 SIGALRM이 오면 시그널을 놓치고 영원히 잔다. 시그널을 막아 둔 채 검사하고, sigsuspend()가 마스크를 풀면서 잠들게 하면 이 틈이 없다.

시그널별 동작은 다음과 같다.

| 시그널 | 하는 일 |
|---|---|
| SIGALRM | 알림 시각이 됨. 그 시각의 규칙을 모두 보내고 다음 시각을 다시 계산 |
| SIGHUP | 설정과 알림 규칙을 다시 읽음 |
| SIGINT, SIGTERM | 반복을 끝내고 종료. atexit()로 pid 파일 삭제 |

핸들러는 volatile sig_atomic_t 플래그만 바꾸고 모든 작업은 반복문 안에서 한다. SA_RESTART는 주지 않았다. sigsuspend()가 시그널로 바로 깨어나야 하기 때문이다.

### 4.6 알림 표시 (notify.c)

학교 서버에는 GUI가 없어서, 내가 로그인한 터미널(PuTTY 창)에 글자를 직접 쓴다.

1. getutxent()로 로그인 목록을 훑어 계정 이름이 내 것(getpwuid(getuid())의 이름)인 터미널만 고른다.
2. open("/dev/pts/N", O_WRONLY | O_NOCTTY | O_NONBLOCK)로 열고 write()한다. O_NOCTTY는 데몬이 그 터미널을 제어 터미널로 갖지 않게 하고, O_NONBLOCK은 멈춘 터미널 때문에 데몬이 막히지 않게 한다.
3. 다른 사람 터미널은 계정 이름 비교에서 걸러지고, 열려 해도 권한이 없어 open()이 실패한다.
4. GUI가 있는 Linux(DISPLAY가 있을 때)에서는 fork()와 execlp("notify-send")로 데스크톱 알림도 띄운다.
5. 열린 터미널이 없으면 daemon.log에만 남는다.

## 5. 교안과 대응표

교안 PDF에서 함수 이름이 처음 나오는 쪽을 찾았다(L은 Lecture 번호, p는 쪽).

| 교안 | 함수 | 쓰는 곳 | 교안 쪽 |
|---|---|---|---|
| L2 File I/O | open, read, write, close | 저장 파일, pid 파일, 로그, 터미널 쓰기 | L2 p2-8 |
| L2 | dup2 | daemon.c 표준 입출력 연결 | L2 p34-37 |
| L2 | O_NONBLOCK, O_NOCTTY | notify.c 터미널 열기 | L2 p7-8 |
| L3 Files and Directories | stat, fstat (st_mtime) | cache.c 다시 받을지 판단 | L3 p2-5 |
| L3 | mkdir | cache.c 저장 폴더 | L3 p54-56 |
| L3 | rename, unlink | cache.c, alarm.c 임시 파일 교체와 삭제 | L3 p41-42, p38-40 |
| L3 | umask, chdir | daemon.c | L3 p22-23, p72-73 |
| L3 | access | config.c PATH에서 실행 파일 찾기 | L3 p4-5 |
| L4 Standard I/O | fopen, fgets | config.c, alarm.c 설정과 규칙 읽기 | L4 p12, p25 |
| L5 System Data Files | time, localtime, mktime, strftime | date.c, daemon.c, cache.c | L5 p2-7 |
| L6 Environment | getenv | 홈 폴더, PATH | L6 p23 |
| L6 | atexit, exit, _exit | pid 파일 정리, 자식 종료 | L6 p3-8 |
| L7 Process Control | fork | fetch.c, daemon.c, notify.c | L7 p5-8 |
| L7 | waitpid | fetch.c, notify.c 자식 기다리기 | L7 p20-24 |
| L7 | execlp | notify.c notify-send 실행 | L7 p36-40 |
| L7 | getpwuid | 내 계정, 홈 폴더 | L7 p57 |
| L8 Signal | sigaction, signal | daemon.c 핸들러 등록, fetch.c 기본 동작 복귀 | L8 p41-43 |
| L8 | sigprocmask, sigemptyset, sigaddset | 시그널 막기와 풀기 | L8 p38-47 |
| L8 | sigsuspend | daemon.c 기다리기 | L8 p48 |
| L8 | alarm, SIGALRM | 알림 시각 예약, 받기 제한 시간 | L8 p29-30 |
| L8 | kill, SIGHUP, SIGTERM, SIGINT | 규칙 다시 읽기, 종료 | L8 p3-6, p18-19, p25 |
| L9 IPC | pipe | fetch.c 자식에서 부모로 HTML 전달 | L9 p3-6 |

setsid()는 교안에서 설명한 쪽을 찾지 못했다. L8 p23의 함수 목록에만 이름이 나오고, session과 제어 터미널 개념은 L8 p3-4와 L7 p47에 있다. 발표에서는 "교안의 session 개념을 구현하는 함수"로 설명하는 것이 안전하다.

## 6. 교안에 없는 부분

| 함수 | 쓰는 곳 | 이유 |
|---|---|---|
| socket, connect, getaddrinfo | https.c | 사이트에 접속하려면 필요. 교안 L3에는 socket이 파일 종류로만 나온다 |
| BearSSL | https.c | 학교 서버 OpenSSL이 사이트의 암호 방식을 지원하지 않음 |
| getutxent | notify.c | 로그인한 터미널 목록을 얻기 위해 |
| realpath | config.c | 실행 파일의 절대 경로를 구하기 위해 |
| isatty | display.c | 출력이 터미널일 때만 굵은 글씨를 쓰기 위해 |

## 7. 실행 확인 결과

| 확인 | 환경 | 결과 |
|---|---|---|
| 빌드 | Linux(Docker), 학교 서버 Solaris 11.3, WSL Ubuntu | 경고 없이 빌드됨 |
| 사이트 접속 | 세 환경 모두 | BearSSL로 TLS 1.2 ECDHE 접속 성공, 식단 출력 |
| 인증서 검증 | Docker | 다른 사이트(google) 접속 시 인증서 검증 오류로 거부 |
| 상주 모드 분리 | 학교 서버 | 부모 프로세스 1, 연결된 터미널 없음 |
| 중복 실행 | 학교 서버 | "이미 실행 중입니다"로 거부 |
| SIGALRM 알림 | 학교 서버 11/23 20:05 | 설정한 20:05:00 정각에 알림, 다음 알림을 하루 뒤로 예약 |
| 실행 중 규칙 추가 | 학교 서버 11/25 | 규칙 2개에서 3개로 다시 읽은 기록, 20:19:00에 알림 |
| SIGHUP | 학교 서버 | 설정 변경(수림에서 KB)이 반영됨 |
| 종료 | 학교 서버 | stop 후 pid 파일 삭제 |
| 상주 유지 | WSL | 시작한 셸을 닫아도 프로세스가 살아 있고 23:14:01에 알림 |

학교 서버의 알림 시험에서 로그는 "터미널 1곳" 또는 "터미널 0곳"으로 남았다. 0곳이면 그 시각에 알림을 받을 로그인 터미널을 찾지 못한 것이고, 이때 알림은 로그에만 남는다. WSL에서도 0곳이었는데 이유는 확인하지 않았다.

아직 확인하지 못한 것은 다음과 같다.
- PuTTY 화면에 알림이 실제로 어떻게 보이는지 직접 캡처로 확인하지 않았다. 발표 전에 시연 리허설에서 확인해야 한다.
- 학교 서버에서 몇 주 이상 계속 실행했을 때의 동작은 시험하지 않았다.

## 8. 한계와 소감

한계
- 다음 주 식단이 올라오기 전에는 "미등록"이라 월간 보기가 완성되지 않는다.
- 로그인한 터미널이 없으면 알림이 화면에 뜨지 않는다. PC 알림은 학교 서버가 PC로 먼저 연결할 수 없어서 이 프로그램만으로는 되지 않는다.
- 끼니 종료 시각은 학기 시간표로 고정돼 있다.

소감
- 서버에서 curl이 실패한 원인을 찾는 데 가장 오래 걸렸다. openssl s_client로 암호 방식을 하나씩 확인해서 서버 라이브러리에 ECDHE가 없다는 것을 알아냈다.
- sigsuspend()를 쓰는 이유가 교안에서는 짧게 지나갔는데, 직접 알림 시각에 맞춰 깨우는 프로그램을 만들어 보니 pause()와 달리 시그널을 놓치지 않는다는 점이 와닿았다.
- fork와 pipe는 식단 받기, 데몬 분리, notify-send 실행에 반복해서 쓰이며 같은 패턴이라는 것을 확인했다.
