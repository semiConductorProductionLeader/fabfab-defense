package com.fabdefense.server.game;

import java.util.List;

/**
 * 계정·프로필·나가기 기록 저장 (구현사항 29 §3). 저장만 하고 규칙은 Accounts가 갖는다.
 * 실제는 store/JdbcAccountStore, 테스트는 MemoryAccountStore.
 */
public interface AccountStore {
    /** 저장된 프로필. data는 JSON 글자 */
    record StoredProfile(long rev, String data) {
    }

    /** 지운 계정의 구매 기록 계정 칸 (240 §2) */
    String DELETED_ACCOUNT = "-deleted-";

    /** id가 이미 있거나 지운 계정 id면 false */
    boolean createAccount(String id, String secretHash, long now);

    /**
     * 계정 삭제 (240 §2): 계정·기기 키·외부 연결·프로필·이탈·개인 우편·재생 줄·표시를 지우고, 구매 기록은 계정 칸을
     * DELETED_ACCOUNT로 가리고, 지운 id를 남긴다. 한 트랜잭션. 계정이 없었으면 아무것도 안 하고 Deletion.NONE.
     * 지우기 전에 연결 줄을 잠가 애플 리프레시 토큰을 읽어 돌려준다 (244 §4-2)
     */
    Deletion deleteAccount(String id, long now);

    /** 계정 삭제 결과 (244 §4-2). appleRefreshTokens: 지운 연결 줄에 있던 애플 리프레시 토큰들 (폐기할 것) */
    record Deletion(boolean existed, List<String> appleRefreshTokens) {
        public static final Deletion NONE = new Deletion(false, List.of());
    }

    /** 없으면 null */
    String secretHash(String id);

    /** 없으면 null */
    StoredProfile loadProfile(String id);

    /** 저장된 rev보다 클 때만(또는 처음) 저장하고 true. 지운 계정이면 IllegalStateException (240 §2) */
    boolean putProfile(String id, long rev, String data, long now);

    void addLeave(String id, long at);

    /** since 이상인 나가기 시각들 (오름차순) */
    List<Long> leavesSince(String id, long since);

    void deleteLeavesBefore(String id, long before);

    /** 결제 거래 기록 (37 §3). 거래 id가 이미 있으면 false */
    boolean addPurchase(String receipt, String accountId, String product, long at);

    /** 거래 id를 기록한 계정. 없으면 null */
    String purchaseAccount(String receipt);

    /**
     * 결제 지급 (215 §6-5): 거래 기록과 프로필 저장을 한 트랜잭션으로. 거래 키가 이미 있으면 둘 다 하지 않고 false.
     * 프로필 rev가 맞지 않으면(저장된 rev ≥ rev) 둘 다 되돌리고 IllegalStateException.
     */
    default boolean putProfileWithPurchase(String id, long rev, String data, long now, String txKey, String product) {
        return putProfileWithPurchase(id, rev, data, now, txKey, product, null);
    }

    /** 위와 같고 지급 항목 JSON도 거래 줄에 (246 §2-1). items null = 없음 */
    default boolean putProfileWithPurchase(String id, long rev, String data, long now, String txKey, String product,
            String items) {
        return putProfileWithPurchase(id, rev, data, now, txKey, product, items, null);
    }

    /** 위와 같고 결제 환경도 (289 §5: production·sandbox·google·google_test·google_promo·fake, null = 모름) */
    boolean putProfileWithPurchase(String id, long rev, String data, long now, String txKey, String product,
            String items, String env);

    /** 결제 거래 한 줄 (246 §2-1). revokedAt null = 살아 있음. env = 결제 환경 (289 §5, 옛 줄 null) */
    record StoredPurchase(String receipt, String account, String product, long at, String items, Long revokedAt,
            String revokeReason, String revokeDetail, String env) {
        public StoredPurchase(String receipt, String account, String product, long at, String items, Long revokedAt,
                String revokeReason, String revokeDetail) {
            this(receipt, account, product, at, items, revokedAt, revokeReason, revokeDetail, null);
        }
    }

    /** 이 계정의 since(밀리초) 이후 결제 중 환경이 envs 중 하나인 줄 수 (289 §5 샌드박스 하루 상한) */
    int purchasesSince(String account, long since, List<String> envs);

    /** 거래 키의 결제 줄. 없으면 null */
    StoredPurchase purchase(String txKey);

    /** 계정의 결제 줄, 최근 것부터 limit개 */
    List<StoredPurchase> purchasesOf(String account, int limit);

    /** 회수된 결제 줄 (모든 계정), 회수 때 최근 것부터 limit개 (268 §2-1) */
    List<StoredPurchase> revokedPurchases(int limit);

    /**
     * 프로필 조건부 저장 + 결제 줄 회수/되돌림 한 트랜잭션 (246 §2-4). revoke: 그 계정의 살아 있는 줄만 회수 표시.
     * !revoke: 회수된 줄만 표시를 푼다. 줄이 안 바뀌면 둘 다 안 하고 false. rev가 맞지 않으면 되돌리고 IllegalStateException
     */
    boolean putProfileWithRevoke(String id, long rev, String data, long now, String txKey, boolean revoke,
            String reason, String detail);

    /** 프로필 없이 줄만 회수 표시 (지운 계정). 이미 회수면 false */
    boolean markPurchaseRevoked(String txKey, long now, String reason);

    /**
     * 비소모 상품 복원 옮기기 (323 §2): 결제 줄의 계정 from → id + 프로필 조건부 저장 한 트랜잭션. 줄이 없거나 from 것이 아니거나
     * 회수됐으면 둘 다 안 하고 false. rev가 맞지 않으면 되돌리고 IllegalStateException
     */
    boolean putProfileWithMove(String id, long rev, String data, long now, String txKey, String from);

    /** 이 계정에 그 상품의 회수되지 않은 결제 줄이 있나 (323 §2) */
    boolean hasActivePurchase(String account, String product);

    /** 환불 횟수 += delta (0 아래로 안 감), 새 값. 계정 표시 count는 그대로 (246 §2-2) */
    int addRefund(String account, int delta, long now);

    /** 환불 횟수 (없으면 0) */
    int refundCount(String account);

    /** 결제 쪽 상태 값 (구글 무효 구매 커서, 246 §2-3). 없으면 null */
    Long iapCursor(String name);

    void setIapCursor(String name, long value);

    /** 운영자 우편 (179 §3). target null = 모두. title·body·items는 JSON 글자. expires 0 = 기한 없음 (유닉스 초) */
    record StoredMail(long id, String target, String title, String body, String items, long at, long expires) {
    }

    /** 새 우편 번호. 지운 계정 앞이면 넣지 않고 0 (240 §2) */
    long addMail(String target, String title, String body, String items, long at, long expires);

    /** 모두 또는 그 계정 앞이고 기한이 남은 우편 (expires 0 또는 > now) */
    List<StoredMail> mailsFor(String account, long now);

    /** 없으면 false */
    boolean deleteMail(long id);

    /** 한 통 (기한 지난 것도). 없으면 null */
    StoredMail findMail(long id);

    /** 제목·본문·아이템을 바꾼다 (179 §3 바뀜 3). 없거나 이미 기한이 지났으면 false (updateMailExpires와 같은 까닭) */
    boolean updateMailContent(long id, String title, String body, String items, long now);

    /**
     * 기한만 바꾼다 (expires 0 = 기한 없음). 없거나 이미 기한이 지났으면 false — 지난 우편의 받기 기록은
     * Mailbox.claim이 지우므로 다시 살리면 두 번 받을 수 있다 (179 §3 바뀜 2)
     */
    boolean updateMailExpires(long id, long expires, long now);

    /** 최근 우편 limit통 (새것부터, 기한 지난 것도) */
    List<StoredMail> recentMails(int limit);

    /** 외부 계정 연결 (181 §3). 외부 계정이 이미 붙었거나 이 계정에 같은 제공자가 있으면 false */
    boolean linkIdentity(String provider, String subject, String accountId, long now);

    /** 외부 계정이 붙은 계정. 없으면 null */
    String identityAccount(String provider, String subject);

    /** 이 계정에 붙은 제공자들 (이름순) */
    List<String> identities(String accountId);

    /** identities.apple_refresh 최대 길이 (244 §4-2) */
    int MAX_APPLE_REFRESH = 1024;

    /** 애플 연결 줄(provider = apple, subject)에 리프레시 토큰을 쓴다 (244 §4-2). 줄이 없으면(그사이 삭제) false */
    boolean setAppleRefresh(String subject, String refreshToken);

    /** 추가 기기 키 (181 §3). 넣은 뒤 최근 keep개만 남긴다 */
    void addKey(String accountId, String secretHash, long now, int keep);

    /** 추가 기기 키들 (accounts.secret_hash 빼고) */
    List<String> keyHashes(String accountId);

    // ---- 판 보상 재생 줄·계정 표시 (224 §4-1) ----

    /** 재생 줄 상태: 기다리는 것 (일꾼이 집는다) */
    List<String> AUDIT_DUE = List.of("queued", "held", "pair_wait");

    /** 판 보상 줄 하나 (match_id, 자리). claim·reward는 JSON 글자, recording은 재생 입력(끝나면 빈 글자) */
    record Audit(String matchId, int seat, String account, String status, String reason, String claim, String reward,
            String recording, int attempts, long notBefore, long createdAt) {
    }

    /** 이미 있으면 false */
    boolean addAudit(Audit a);

    /**
     * 여러 노드 (248 §11-1): 판을 연 노드 이름과 함께 적는다. 재생은 그 노드가 먼저 한다 — 판 장부(자리 보상·2배·
     * 받을 연결)가 그 노드 메모리에 있다. 한 대 모드면 node "" (아무 노드나)
     */
    default boolean addAudit(Audit a, String node) {
        return addAudit(a);
    }

    /** 없으면 null */
    Audit audit(String matchId, int seat);

    /**
     * 상태가 expect일 때만 바꾼다 (한 줄을 두 번 처리하지 않게). reward null = 그대로. 끝난 상태로 가면 recording을 비운다
     * (clearRecording). 바꿨으면 true
     */
    boolean updateAudit(String matchId, int seat, String expect, String status, String reason, String reward,
            int attempts, long notBefore, boolean clearRecording, long now);

    /**
     * 재생 줄 선점 (248 §11-1): 상태가 status이고 not_before가 notBefore 그대로일 때만 not_before를 newNotBefore로 바꾼다.
     * 바꿨으면 true — 이 노드가 재생한다 (여러 노드가 같은 줄을 두 번 재생하지 않게)
     */
    boolean claimAudit(String matchId, int seat, String status, long notBefore, long newNotBefore);

    /** not_before ≤ now이고 기다리는 상태(AUDIT_DUE)인 줄, not_before 순 limit개 */
    List<Audit> dueAudits(long now, int limit);

    /**
     * 이 노드가 재생할 줄 (248 §11-1): 노드가 비었거나 이 노드 것, 또는 not_before ≤ orphanBefore (주인 노드가 오래
     * 집지 않음 — 없어졌거나 멈춤). node가 비면 dueAudits와 같다
     */
    default List<Audit> dueAudits(long now, int limit, String node, long orphanBefore) {
        return dueAudits(now, limit);
    }

    /** 이 계정의 since(밀리초) 이후 줄 수 (하루 판 수) */
    int auditsSince(String account, long since);

    /** 이 계정의 since 이후 줄 중 아직 재생을 기다리는(queued·held) 줄이 claim에 needle 글자를 품었나 (342 §2-5 pending) */
    boolean openAuditWith(String account, long since, String needle);

    // ---- 오늘의 도전 순위 (340 §5, 342 §2-4) ----

    /**
     * 기록 한 줄: 그날·계정마다 하나. achievedAt = 판 결과를 낸 때(재생 줄 created_at, 밀리초). 닉네임은 기록을 쓸 때의 값
     * (nickA −1 = 없음)
     */
    record DailyScore(long day, String account, boolean won, int wave, long achievedAt, String matchId, long nickA,
            long nickN, long nickNum) {
        /** 순위가 이 기록보다 앞인가: 이김 → 웨이브 큰 순 → 먼저 세운 기록 */
        public boolean beats(DailyScore o) {
            if (won != o.won) {
                return won;
            }
            if (wave != o.wave) {
                return wave > o.wave;
            }
            return achievedAt < o.achievedAt;
        }
    }

    /** 그날 그 계정 기록보다 앞서면 바꾼다 (없으면 넣는다). 바꿨거나 넣었으면 true */
    boolean putDailyScore(DailyScore s);

    /** 없으면 null */
    DailyScore dailyScore(long day, String account);

    /** 순위 차례 (이김 → 웨이브 큰 순 → 먼저 → 계정 id) limit줄 */
    List<DailyScore> dailyTop(long day, int limit);

    /** 그날 s보다 순위가 앞선 줄 수 (순위 = 이 값 + 1, 같은 기록은 같은 순위) */
    int dailyAhead(DailyScore s);

    /** 그날 기록이 있는 계정 수 */
    int dailyPlayers(long day);

    /** 닉네임을 바꿨다: 그날 그 계정 기록의 이름도 (없으면 그대로) */
    void renameDailyScore(long day, String account, long nickA, long nickN, long nickNum);

    // ---- 로그인 nonce·계정 바꾸기 표 (181 §4, 248 §11-2: 여러 노드가 나눠 쓰게 DB에) ----

    /** nonce 또는 표. target은 표가 가리키는 계정 (nonce는 null) */
    record AuthPending(String value, String target, long expiresAt) {
    }

    String PENDING_NONCE = "nonce";
    String PENDING_TICKET = "ticket";

    /** 계정마다 kind 하나: 앞의 것은 버린다. 만료된 줄(모든 계정)도 이때 지운다 */
    void putAuthPending(String kind, String account, String value, String target, long expiresAt, long now);

    /** 없으면 null */
    AuthPending authPending(String kind, String account);

    /** value가 그대로일 때만 지운다. 지웠으면 true (한 번만 쓰이게: 동시에 둘이 쓰면 하나만 true) */
    boolean removeAuthPending(String kind, String account, String value);

    /** 지운 계정 (240 §2-2): 그 계정의 줄과 그 계정을 가리키는 표 */
    void forgetAuthPending(String account);

    /** 기다리는 줄 수 */
    int pendingAudits();

    /**
     * 이 계정의 since 이후 보류로 들어간 줄 수 (289 §2): held·granted·rejected, 또는 보류였던 error(reward가 "{}")
     */
    int heldSince(String account, long since);

    /** 재생으로 확인된 줄 수 (ok·granted), 289 §3 믿을 만한 계정 */
    int verifiedAudits(String account);

    /** 상태가 status인 줄, 최근(updated) 것부터 limit개 (289 §13 운영자 보기) */
    List<Audit> auditsWithStatus(String status, int limit);

    /** 지급했지만 확인 못 한(error) 줄 수 표시 (289 §1). 없으면 0 */
    int unverified(String account);

    /** unverified +1 */
    void addUnverified(String account, long now);

    /** unverified = 0 (보류 판이 재생으로 맞았다) */
    void clearUnverified(String account, long now);

    /** 계정 표시 횟수 (없으면 0) */
    int flagCount(String account);

    /** 표시 +1, 이유 */
    void addFlag(String account, String reason, long now);

    /**
     * 프로필 저장 + 줄 상태 바꾸기 한 트랜잭션 (224 §4-3). 줄 상태가 expect가 아니면 둘 다 안 하고 false.
     * rev가 맞지 않으면 되돌리고 IllegalStateException. reward null = 그대로
     */
    boolean putProfileWithAudit(String id, long rev, String data, long now, String matchId, int seat, String expect,
            String status, String reason, String reward);

    // ---- 여러 노드 공유 상태 (317) ----

    /**
     * 계정 잠금 (317 §2): 이 계정의 profiles 줄을 잠근 트랜잭션 안에서 body. 다른 노드의 같은 계정 쓰기는 body가 끝날
     * 때까지 기다린다. 줄이 아직 없으면(처음 프로필) 잠글 것이 없다 — 그때의 INSERT 충돌은 putProfile이 false로 알린다
     */
    <T> T withProfileLock(String id, java.util.function.Supplier<T> body);

    /**
     * 지급 저장 + 재생 줄 넣기 한 트랜잭션 (317 §4-2). 줄 (match_id, seat)이 이미 있으면(다른 노드가 먼저 지급) 둘 다 안 하고
     * false. rev가 맞지 않으면 되돌리고 IllegalStateException
     */
    boolean putProfileAddAudit(String id, long rev, String data, long now, Audit a, String node);

    /** 노드 사이 사건 (317 §3): kind = logout·profile */
    record NodeEvent(long id, String kind, String account, String node) {
    }

    void addNodeEvent(String kind, String account, String node, long now);

    /** id > afterId이고 이 노드가 쓰지 않은 줄, id 순 limit개 */
    List<NodeEvent> nodeEvents(long afterId, String node, int limit);

    /** 가장 큰 사건 id (없으면 0) — 켤 때 이전 줄을 건너뛰려고 */
    long lastNodeEventId();

    void purgeNodeEvents(long before);

    /**
     * 판 머리 (317 §4-1). accounts는 자리 순서, log는 협동 입력 기록(끝나기 전엔 null). dailyDay = 오늘의 도전 판의 날 번호
     * (342 §2-2), 보통 판은 null
     */
    record StoredMatch(String id, String node, String version, boolean solo, boolean friend, int difficulty,
            String config, List<String> accounts, long startedAt, Long endedAt, String log, Long dailyDay) {
        public StoredMatch(String id, String node, String version, boolean solo, boolean friend, int difficulty,
                String config, List<String> accounts, long startedAt, Long endedAt, String log) {
            this(id, node, version, solo, friend, difficulty, config, accounts, startedAt, endedAt, log, null);
        }
    }

    /** 이미 있으면 false */
    boolean addMatch(StoredMatch m);

    /** 판이 끝났다: ended_at과 협동 기록 (혼자 하기는 log null). 줄이 없으면 false */
    boolean endMatch(String id, long now, String log);

    StoredMatch loadMatch(String id);

    void deleteMatch(String id);

    /** started_at < before 줄 지우기. 지운 수 */
    int purgeMatches(long before);

    /**
     * 임대 선점 (317 §5): iap_state 줄 name의 값(임대 끝 시각)이 now보다 과거이면(또는 줄이 없으면) until로 바꾸고 true.
     * 여러 노드 중 하나만 true
     */
    boolean claimLease(String name, long now, long until);
}
