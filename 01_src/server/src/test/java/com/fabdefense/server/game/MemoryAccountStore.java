package com.fabdefense.server.game;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** 테스트용 메모리 AccountStore. */
public final class MemoryAccountStore implements AccountStore {
    public final Map<String, String> accounts = new HashMap<>();
    public final Map<String, StoredProfile> profiles = new HashMap<>();
    public final Map<String, List<Long>> leaves = new HashMap<>();
    /** 거래 id → 계정 */
    public final Map<String, String> purchases = new HashMap<>();

    @Override
    public synchronized boolean createAccount(String id, String secretHash, long now) {
        return accounts.putIfAbsent(id, secretHash) == null;
    }

    @Override
    public synchronized String secretHash(String id) {
        return accounts.get(id);
    }

    @Override
    public synchronized StoredProfile loadProfile(String id) {
        return profiles.get(id);
    }

    @Override
    public synchronized boolean putProfile(String id, long rev, String data, long now) {
        StoredProfile old = profiles.get(id);
        if (old != null && old.rev() >= rev) {
            return false;
        }
        profiles.put(id, new StoredProfile(rev, data));
        return true;
    }

    @Override
    public synchronized void addLeave(String id, long at) {
        leaves.computeIfAbsent(id, k -> new ArrayList<>()).add(at);
    }

    @Override
    public synchronized List<Long> leavesSince(String id, long since) {
        return leaves.getOrDefault(id, List.of()).stream().filter(t -> t >= since).sorted().toList();
    }

    @Override
    public synchronized void deleteLeavesBefore(String id, long before) {
        List<Long> l = leaves.get(id);
        if (l != null) {
            l.removeIf(t -> t < before);
        }
    }

    @Override
    public synchronized boolean addPurchase(String receipt, String accountId, String product, long at) {
        return purchases.putIfAbsent(receipt, accountId) == null;
    }

    @Override
    public synchronized String purchaseAccount(String receipt) {
        return purchases.get(receipt);
    }
}
