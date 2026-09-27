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
    /** 시험: 거래 조회가 늘 없음 (확인과 저장 사이에 다른 계정이 넣은 경우를 흉내, 215 §6-5) */
    public boolean hidePurchases;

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
        return hidePurchases ? null : purchases.get(receipt);
    }

    @Override
    public synchronized boolean putProfileWithPurchase(String id, long rev, String data, long now, String txKey,
            String product) {
        if (purchases.containsKey(txKey)) {
            return false;
        }
        StoredProfile old = profiles.get(id);
        if (old != null && old.rev() >= rev) {
            throw new IllegalStateException("profile rev conflict");
        }
        purchases.put(txKey, id);
        profiles.put(id, new StoredProfile(rev, data));
        return true;
    }

    public final List<StoredMail> mails = new ArrayList<>();

    @Override
    public synchronized long addMail(String target, String title, String body, String items, long at, long expires) {
        long id = mails.stream().mapToLong(StoredMail::id).max().orElse(0) + 1;
        mails.add(new StoredMail(id, target, title, body, items, at, expires));
        return id;
    }

    @Override
    public synchronized List<StoredMail> mailsFor(String account, long now) {
        return mails.stream().filter(m -> (m.target() == null || m.target().equals(account))
                && (m.expires() == 0 || m.expires() > now)).toList();
    }

    @Override
    public synchronized boolean deleteMail(long id) {
        return mails.removeIf(m -> m.id() == id);
    }

    @Override
    public synchronized List<StoredMail> recentMails(int limit) {
        return mails.reversed().stream().limit(limit).toList();
    }

    /** "provider/subject" → 계정 */
    public final Map<String, String> identities = new HashMap<>();
    /** 계정 → 추가 기기 키 (넣은 순서) */
    public final Map<String, List<String>> keys = new HashMap<>();

    @Override
    public synchronized boolean linkIdentity(String provider, String subject, String accountId, long now) {
        if (identities.containsKey(provider + "/" + subject) || identities(accountId).contains(provider)) {
            return false;
        }
        identities.put(provider + "/" + subject, accountId);
        return true;
    }

    @Override
    public synchronized String identityAccount(String provider, String subject) {
        return identities.get(provider + "/" + subject);
    }

    @Override
    public synchronized List<String> identities(String accountId) {
        return identities.entrySet().stream().filter(e -> e.getValue().equals(accountId))
                .map(e -> e.getKey().substring(0, e.getKey().indexOf('/'))).sorted().toList();
    }

    @Override
    public synchronized void addKey(String accountId, String secretHash, long now, int keep) {
        List<String> k = keys.computeIfAbsent(accountId, x -> new ArrayList<>());
        k.add(secretHash);
        while (k.size() > keep) {
            k.remove(0);
        }
    }

    @Override
    public synchronized List<String> keyHashes(String accountId) {
        return List.copyOf(keys.getOrDefault(accountId, List.of()));
    }

    // ---- 재생 줄·표시 (224 §4-1) ----
    public final Map<String, Audit> audits = new java.util.LinkedHashMap<>();
    public final Map<String, Integer> flags = new HashMap<>();
    public final Map<String, String> flagReasons = new HashMap<>();

    private static String akey(String matchId, int seat) {
        return matchId + "#" + seat;
    }

    @Override
    public synchronized boolean addAudit(Audit a) {
        return audits.putIfAbsent(akey(a.matchId(), a.seat()), a) == null;
    }

    @Override
    public synchronized Audit audit(String matchId, int seat) {
        return audits.get(akey(matchId, seat));
    }

    @Override
    public synchronized boolean updateAudit(String matchId, int seat, String expect, String status, String reason,
            String reward, int attempts, long notBefore, boolean clearRecording, long now) {
        Audit a = audits.get(akey(matchId, seat));
        if (a == null || !a.status().equals(expect)) {
            return false;
        }
        audits.put(akey(matchId, seat), new Audit(matchId, seat, a.account(), status, reason, a.claim(),
                reward == null ? a.reward() : reward, clearRecording ? "" : a.recording(), attempts, notBefore,
                a.createdAt()));
        return true;
    }

    @Override
    public synchronized List<Audit> dueAudits(long now, int limit) {
        return audits.values().stream().filter(a -> AUDIT_DUE.contains(a.status()) && a.notBefore() <= now)
                .sorted(java.util.Comparator.comparingLong(Audit::notBefore)).limit(limit).toList();
    }

    @Override
    public synchronized int auditsSince(String account, long since) {
        return (int) audits.values().stream().filter(a -> a.account().equals(account) && a.createdAt() >= since).count();
    }

    @Override
    public synchronized int pendingAudits() {
        return (int) audits.values().stream().filter(a -> AUDIT_DUE.contains(a.status())).count();
    }

    @Override
    public synchronized int flagCount(String account) {
        return flags.getOrDefault(account, 0);
    }

    @Override
    public synchronized void addFlag(String account, String reason, long now) {
        flags.merge(account, 1, Integer::sum);
        flagReasons.put(account, reason);
    }

    @Override
    public synchronized boolean putProfileWithAudit(String id, long rev, String data, long now, String matchId,
            int seat, String expect, String status, String reason, String reward) {
        Audit a = audits.get(akey(matchId, seat));
        if (a == null || !a.status().equals(expect)) {
            return false;
        }
        StoredProfile old = profiles.get(id);
        if (old != null && old.rev() >= rev) {
            throw new IllegalStateException("profile rev conflict");
        }
        profiles.put(id, new StoredProfile(rev, data));
        updateAudit(matchId, seat, expect, status, reason, reward, a.attempts(), a.notBefore(), true, now);
        return true;
    }
}
