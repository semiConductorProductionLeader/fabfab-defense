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
}
