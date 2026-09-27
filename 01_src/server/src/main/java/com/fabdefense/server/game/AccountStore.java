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

    /** id가 이미 있으면 false */
    boolean createAccount(String id, String secretHash, long now);

    /** 없으면 null */
    String secretHash(String id);

    /** 없으면 null */
    StoredProfile loadProfile(String id);

    /** 저장된 rev보다 클 때만(또는 처음) 저장하고 true */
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
    boolean putProfileWithPurchase(String id, long rev, String data, long now, String txKey, String product);

    /** 운영자 우편 (179 §3). target null = 모두. title·body·items는 JSON 글자. expires 0 = 기한 없음 (유닉스 초) */
    record StoredMail(long id, String target, String title, String body, String items, long at, long expires) {
    }

    /** 새 우편 번호 */
    long addMail(String target, String title, String body, String items, long at, long expires);

    /** 모두 또는 그 계정 앞이고 기한이 남은 우편 (expires 0 또는 > now) */
    List<StoredMail> mailsFor(String account, long now);

    /** 없으면 false */
    boolean deleteMail(long id);

    /** 최근 우편 limit통 (새것부터, 기한 지난 것도) */
    List<StoredMail> recentMails(int limit);

    /** 외부 계정 연결 (181 §3). 외부 계정이 이미 붙었거나 이 계정에 같은 제공자가 있으면 false */
    boolean linkIdentity(String provider, String subject, String accountId, long now);

    /** 외부 계정이 붙은 계정. 없으면 null */
    String identityAccount(String provider, String subject);

    /** 이 계정에 붙은 제공자들 (이름순) */
    List<String> identities(String accountId);

    /** 추가 기기 키 (181 §3). 넣은 뒤 최근 keep개만 남긴다 */
    void addKey(String accountId, String secretHash, long now, int keep);

    /** 추가 기기 키들 (accounts.secret_hash 빼고) */
    List<String> keyHashes(String accountId);
}
