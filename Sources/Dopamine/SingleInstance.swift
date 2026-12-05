import Foundation

// 한 번에 하나만 실행한다. 로그인 때 앱을 띄우는 게 둘이면(예: 라벨만 바꾼 옛 LaunchAgent가 남은 경우)
// 메뉴바에 알약이 두 개 뜬다. 게다가 서로의 상태를 모르는 두 인스턴스가 같은 disablesleep 플래그를 건드려서
// 한쪽을 끄면 다른 쪽은 채워진 알약인데도 뚜껑을 닫으면 잠든다 — '채워진 알약 = 뚜껑 닫아도 안전'이 깨진다.
// 그래서 잠금을 먼저 잡은 쪽만 남고, 나머지는 아무것도 건드리지 않고 바로 끝난다.
//
// flock은 원자적이라 로그인 때 동시에 떠도 정확히 하나만 이긴다. 잠금은 프로세스가 끝나면(크래시·SIGKILL 포함)
// 커널이 풀어 주므로 찌꺼기가 남지 않는다. 잠금 파일은 시스템이 지우지 않는 Application Support에 둔다
// ($TMPDIR은 며칠 안 쓴 파일을 시스템이 지워서, 오래 켜 두는 허브 맥에선 잠금이 무력해질 수 있다).
enum SingleInstance {
    /// 이 프로세스가 유일한 도파민이 되면 true, 이미 다른 도파민이 떠 있으면 false.
    /// 잠금 파일을 못 만드는 등 예외 상황에선 막지 않는다(true) — 앱이 아예 안 뜨는 것보다 낫다.
    static func acquire() -> Bool {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return true
        }
        let dir = support.appendingPathComponent("com.akf0526.dopamine", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let path = dir.appendingPathComponent("instance.lock").path

        // O_CLOEXEC: caffeinate·pmset 같은 자식 프로세스가 잠금을 물려받지 않게(물려받으면 앱이 죽어도 잠금이 남는다).
        let fd = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard fd >= 0 else { return true }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            return true   // fd는 일부러 닫지 않는다 — 프로세스가 끝날 때까지 열려 있어야 잠금이 유지된다
        }
        let err = errno
        close(fd)
        return err != EWOULDBLOCK   // 다른 인스턴스가 잡고 있을 때만 물러난다
    }
}
