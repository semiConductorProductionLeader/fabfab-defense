package com.fabdefense.server.game;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** 테스트용 메모리 AccountStore. */
public class MemoryAccountStore implements AccountStore {
    public final Map<String, String> accounts = new HashMap<>();
    public final Map<String, StoredProfile> profiles = new HashMap<>();
    public final Map<String, List<Long>> leaves = new HashMap<>();
    /** 거래 id → 계정 */
    public final Map<String, String> purchases = new HashMap<>();
    /** 시험: 거래 조회가 늘 없음 (확인과 저장 사이에 다른 계정이 넣은 경우를 흉내, 215 §6-5) */
    public boolean hidePurchases;
    /** 거래 id → 결제 줄 (246 §2-1) */
    public final Map<String, StoredPurchase> purchaseRows = new HashMap<>();
    /** 환불 횟수 (246 §2-2) */
    public final Map<String, Integer> refunds = new HashMap<>();
    public final Map<String, Long> iapState = new HashMap<>();

    /** 지운 계정 id (240 §2) */
    public final java.util.Set<String> deleted = new java.util.HashSet<>();

    @Override
    public synchronized boolean createAccount(String id, String secretHash, long now) {
        return !deleted.contains(id) && accounts.putIfAbsent(id, secretHash) == null;
    }

    @Override
    public synchronized Deletion deleteAccount(String id, long now) {
        if (accounts.remove(id) == null) {
            return Deletion.NONE;
        }
        keys.remove(id);
        List<String> tokens = identities.entrySet().stream().filter(e -> e.getValue().equals(id))
                .map(e -> appleRefresh.remove(e.getKey())).filter(t -> t != null).toList();
        identities.values().removeIf(id::equals);
        profiles.remove(id);
        leaves.remove(id);
        mails.removeIf(m -> id.equals(m.target()));
        audits.values().removeIf(a -> a.account().equals(id));
        flags.remove(id);
        flagReasons.remove(id);
        forgetAuthPending(id);
        purchases.replaceAll((k, v) -> v.equals(id) ? DELETED_ACCOUNT : v);
        purchaseRows.replaceAll((k, r) -> r.account().equals(id) ? withAccount(r, DELETED_ACCOUNT) : r);
        refunds.remove(id);
        unverified.remove(id);
        dailyScores.values().removeIf(d -> d.account().equals(id));
        deleted.add(id);
        return new Deletion(true, tokens);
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
        if (old == null && deleted.contains(id)) {
            throw new IllegalStateException("deleted account");
        }
        if (old != null && old.rev() >= rev) {
            return false;
        }
        profiles.put(id, new StoredProfile(rev, data));
        return true;
    }

    @Override
    public synchronized void addLeave(String id, long at) {
        if (deleted.contains(id)) {
            return;
        }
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
        if (purchases.putIfAbsent(receipt, accountId) != null) {
            return false;
        }
        purchaseRows.put(receipt, new StoredPurchase(receipt, accountId, product, at, null, null, null, null));
        return true;
    }

    @Override
    public synchronized String purchaseAccount(String receipt) {
        return hidePurchases ? null : purchases.get(receipt);
    }

    @Override
    public synchronized boolean putProfileWithPurchase(String id, long rev, String data, long now, String txKey,
            String product, String items, String env) {
        if (purchases.containsKey(txKey)) {
            return false;
        }
        StoredProfile old = profiles.get(id);
        if (old != null && old.rev() >= rev) {
            throw new IllegalStateException("profile rev conflict");
        }
        if (old == null && deleted.contains(id)) {
            throw new IllegalStateException("deleted account");
        }
        purchases.put(txKey, id);
        purchaseRows.put(txKey, new StoredPurchase(txKey, id, product, now,
                items != null && items.length() <= 4000 ? items : null, null, null, null, env));
        profiles.put(id, new StoredProfile(rev, data));
        return true;
    }

    private static StoredPurchase withAccount(StoredPurchase r, String account) {
        return new StoredPurchase(r.receipt(), account, r.product(), r.at(), r.items(), r.revokedAt(), r.revokeReason(),
                r.revokeDetail(), r.env());
    }

    @Override
    public synchronized StoredPurchase purchase(String txKey) {
        StoredPurchase r = purchaseRows.get(txKey);
        if (r == null && purchases.containsKey(txKey)) {
            // 시험이 purchases에 바로 넣은 줄
            r = new StoredPurchase(txKey, purchases.get(txKey), "", 0, null, null, null, null);
        }
        return r;
    }

    @Override
    public synchronized List<StoredPurchase> purchasesOf(String account, int limit) {
        return purchaseRows.values().stream().filter(r -> r.account().equals(account))
                .sorted(java.util.Comparator.comparingLong(StoredPurchase::at).reversed()
                        .thenComparing(StoredPurchase::receipt))
                .limit(Math.max(0, limit)).toList();
    }

    @Override
    public synchronized List<StoredPurchase> revokedPurchases(int limit) {
        return purchaseRows.values().stream().filter(r -> r.revokedAt() != null)
                .sorted(java.util.Comparator.comparingLong(StoredPurchase::revokedAt).reversed()
                        .thenComparing(StoredPurchase::receipt))
                .limit(Math.max(0, limit)).toList();
    }

    @Override
    public synchronized boolean putProfileWithRevoke(String id, long rev, String data, long now, String txKey,
            boolean revoke, String reason, String detail) {
        StoredPurchase r = purchase(txKey);
        if (r == null || !r.account().equals(id) || (r.revokedAt() == null) != revoke) {
            return false;
        }
        StoredProfile old = profiles.get(id);
        if (old != null && old.rev() >= rev) {
            throw new IllegalStateException("profile rev conflict");
        }
        profiles.put(id, new StoredProfile(rev, data));
        purchaseRows.put(txKey, revoke
                ? new StoredPurchase(r.receipt(), r.account(), r.product(), r.at(), r.items(), now, reason, detail, r.env())
                : new StoredPurchase(r.receipt(), r.account(), r.product(), r.at(), r.items(), null, null, null, r.env()));
        return true;
    }

    @Override
    public synchronized boolean markPurchaseRevoked(String txKey, long now, String reason) {
        StoredPurchase r = purchase(txKey);
        if (r == null || r.revokedAt() != null) {
            return false;
        }
        purchaseRows.put(txKey, new StoredPurchase(r.receipt(), r.account(), r.product(), r.at(), r.items(), now,
                reason, null, r.env()));
        return true;
    }

    @Override
    public synchronized boolean putProfileWithMove(String id, long rev, String data, long now, String txKey,
            String from) {
        StoredPurchase r = purchase(txKey);
        if (r == null || !r.account().equals(from) || r.revokedAt() != null) {
            return false;
        }
        StoredProfile old = profiles.get(id);
        if (old != null && old.rev() >= rev) {
            throw new IllegalStateException("profile rev conflict");
        }
        if (old == null && deleted.contains(id)) {
            throw new IllegalStateException("deleted account");
        }
        purchases.put(txKey, id);
        purchaseRows.put(txKey, withAccount(r, id));
        profiles.put(id, new StoredProfile(rev, data));
        return true;
    }

    @Override
    public synchronized boolean hasActivePurchase(String account, String product) {
        return purchaseRows.values().stream()
                .anyMatch(r -> r.account().equals(account) && r.product().equals(product) && r.revokedAt() == null);
    }

    @Override
    public synchronized int addRefund(String account, int delta, long now) {
        if (deleted.contains(account)) {
            return 0;
        }
        int n = Math.max(0, refunds.getOrDefault(account, 0) + delta);
        refunds.put(account, n);
        return n;
    }

    @Override
    public synchronized int refundCount(String account) {
        return refunds.getOrDefault(account, 0);
    }

    @Override
    public synchronized Long iapCursor(String name) {
        return iapState.get(name);
    }

    @Override
    public synchronized void setIapCursor(String name, long value) {
        iapState.put(name, value);
    }

    public final List<StoredMail> mails = new ArrayList<>();

    @Override
    public synchronized long addMail(String target, String title, String body, String items, long at, long expires) {
        if (target != null && deleted.contains(target)) {
            return 0;
        }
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
    public synchronized StoredMail findMail(long id) {
        return mails.stream().filter(m -> m.id() == id).findFirst().orElse(null);
    }

    @Override
    public synchronized boolean updateMailContent(long id, String title, String body, String items, long now) {
        for (int i = 0; i < mails.size(); i++) {
            StoredMail m = mails.get(i);
            if (m.id() == id && (m.expires() == 0 || m.expires() > now)) {
                mails.set(i, new StoredMail(m.id(), m.target(), title, body, items, m.at(), m.expires()));
                return true;
            }
        }
        return false;
    }

    @Override
    public synchronized boolean updateMailExpires(long id, long expires, long now) {
        for (int i = 0; i < mails.size(); i++) {
            StoredMail m = mails.get(i);
            if (m.id() == id && (m.expires() == 0 || m.expires() > now)) {
                mails.set(i, new StoredMail(m.id(), m.target(), m.title(), m.body(), m.items(), m.at(), expires));
                return true;
            }
        }
        return false;
    }

    @Override
    public synchronized List<StoredMail> recentMails(int limit) {
        return mails.reversed().stream().limit(limit).toList();
    }

    /** "provider/subject" → 계정 */
    public final Map<String, String> identities = new HashMap<>();
    /** "apple/subject" → 리프레시 토큰 (244 §4-2) */
    public final Map<String, String> appleRefresh = new HashMap<>();

    @Override
    public synchronized boolean setAppleRefresh(String subject, String refreshToken) {
        if (!identities.containsKey("apple/" + subject)) {
            return false;
        }
        appleRefresh.put("apple/" + subject, refreshToken);
        return true;
    }

    /** 계정 → 추가 기기 키 (넣은 순서) */
    public final Map<String, List<String>> keys = new HashMap<>();

    @Override
    public synchronized boolean linkIdentity(String provider, String subject, String accountId, long now) {
        if (deleted.contains(accountId) || identities.containsKey(provider + "/" + subject) || identities(accountId).contains(provider)) {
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
        if (deleted.contains(accountId)) {
            return;
        }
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

    /** 재생 줄의 판 노드 (248 §11-1) */
    private final Map<String, String> auditNodes = new HashMap<>();

    @Override
    public synchronized boolean addAudit(Audit a) {
        return addAudit(a, "");
    }

    @Override
    public synchronized boolean addAudit(Audit a, String node) {
        if (audits.putIfAbsent(akey(a.matchId(), a.seat()), a) != null) {
            return false;
        }
        auditNodes.put(akey(a.matchId(), a.seat()), node == null ? "" : node);
        return true;
    }

    @Override
    public synchronized List<Audit> dueAudits(long now, int limit, String node, long orphanBefore) {
        if (node == null || node.isEmpty()) {
            return dueAudits(now, limit);
        }
        return audits.values().stream().filter(a -> AUDIT_DUE.contains(a.status()) && a.notBefore() <= now)
                .filter(a -> {
                    String n = auditNodes.getOrDefault(akey(a.matchId(), a.seat()), "");
                    return n.isEmpty() || n.equals(node) || a.notBefore() <= orphanBefore;
                })
                .sorted(java.util.Comparator.comparingLong(Audit::notBefore)).limit(limit).toList();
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
    public synchronized boolean openAuditWith(String account, long since, String needle) {
        return audits.values().stream().anyMatch(a -> a.account().equals(account) && a.createdAt() >= since
                && (a.status().equals("queued") || a.status().equals("held")) && a.claim().contains(needle));
    }

    // ---- 오늘의 도전 순위 (342 §2-4) ----

    /** "day/account" → 기록 */
    public final Map<String, DailyScore> dailyScores = new HashMap<>();

    @Override
    public synchronized boolean putDailyScore(DailyScore d) {
        String k = d.day() + "/" + d.account();
        DailyScore old = dailyScores.get(k);
        if (deleted.contains(d.account()) || old != null && !d.beats(old)) {
            return false;
        }
        dailyScores.put(k, d);
        return true;
    }

    @Override
    public synchronized DailyScore dailyScore(long day, String account) {
        return dailyScores.get(day + "/" + account);
    }

    @Override
    public synchronized List<DailyScore> dailyTop(long day, int limit) {
        return dailyScores.values().stream().filter(d -> d.day() == day)
                .sorted((x, y) -> x.beats(y) ? -1 : y.beats(x) ? 1 : x.account().compareTo(y.account()))
                .limit(limit).toList();
    }

    @Override
    public synchronized int dailyAhead(DailyScore s) {
        return (int) dailyScores.values().stream().filter(d -> d.day() == s.day() && d.beats(s)).count();
    }

    @Override
    public synchronized int dailyPlayers(long day) {
        return (int) dailyScores.values().stream().filter(d -> d.day() == day).count();
    }

    @Override
    public synchronized void renameDailyScore(long day, String account, long nickA, long nickN, long nickNum) {
        DailyScore d = dailyScores.get(day + "/" + account);
        if (d != null) {
            dailyScores.put(day + "/" + account, new DailyScore(d.day(), d.account(), d.won(), d.wave(), d.achievedAt(),
                    d.matchId(), nickA, nickN, nickNum));
        }
    }

    @Override
    public synchronized int purchasesSince(String account, long since, List<String> envs) {
        return (int) purchaseRows.values().stream()
                .filter(r -> r.account().equals(account) && r.at() >= since && r.env() != null && envs.contains(r.env())).count();
    }

    public final Map<String, Integer> unverified = new HashMap<>();

    @Override
    public synchronized int heldSince(String account, long since) {
        return (int) audits.values().stream().filter(a -> a.account().equals(account) && a.createdAt() >= since
                && !"version".equals(a.reason())
                && (List.of("held", "granted", "rejected").contains(a.status())
                        || (a.status().equals("error") && a.reward().equals("{}")))).count();
    }

    @Override
    public synchronized int verifiedAudits(String account) {
        return (int) audits.values().stream()
                .filter(a -> a.account().equals(account) && List.of("ok", "granted").contains(a.status())).count();
    }

    @Override
    public synchronized List<Audit> auditsWithStatus(String status, int limit) {
        return audits.values().stream().filter(a -> a.status().equals(status)).limit(limit).toList();
    }

    @Override
    public synchronized int unverified(String account) {
        return unverified.getOrDefault(account, 0);
    }

    @Override
    public synchronized void addUnverified(String account, long now) {
        if (!deleted.contains(account)) {
            unverified.merge(account, 1, Integer::sum);
        }
    }

    @Override
    public synchronized void clearUnverified(String account, long now) {
        unverified.remove(account);
    }

    @Override
    public synchronized int pendingAudits() {
        return (int) audits.values().stream()
                .filter(a -> AUDIT_DUE.contains(a.status()) && !"version".equals(a.reason())).count();
    }

    @Override
    public synchronized int flagCount(String account) {
        return flags.getOrDefault(account, 0);
    }

    @Override
    public synchronized void addFlag(String account, String reason, long now) {
        if (deleted.contains(account)) {
            return;
        }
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

    @Override
    public synchronized boolean claimAudit(String matchId, int seat, String status, long notBefore,
            long newNotBefore) {
        Audit a = audits.get(akey(matchId, seat));
        if (a == null || !a.status().equals(status) || a.notBefore() != notBefore) {
            return false;
        }
        audits.put(akey(matchId, seat), new Audit(matchId, seat, a.account(), a.status(), a.reason(), a.claim(),
                a.reward(), a.recording(), a.attempts(), newNotBefore, a.createdAt()));
        return true;
    }

    // ---- 로그인 nonce·표 (248 §11-2) ----
    public final Map<String, AuthPending> pending = new HashMap<>();

    @Override
    public synchronized void putAuthPending(String kind, String account, String value, String target,
            long expiresAt, long now) {
        pending.values().removeIf(p -> p.expiresAt() < now);
        pending.put(kind + "/" + account, new AuthPending(value, target, expiresAt));
    }

    @Override
    public synchronized AuthPending authPending(String kind, String account) {
        return pending.get(kind + "/" + account);
    }

    @Override
    public synchronized boolean removeAuthPending(String kind, String account, String value) {
        AuthPending p = pending.get(kind + "/" + account);
        if (p == null || !p.value().equals(value)) {
            return false;
        }
        pending.remove(kind + "/" + account);
        return true;
    }

    @Override
    public synchronized void forgetAuthPending(String account) {
        pending.keySet().removeIf(k -> k.endsWith("/" + account));
        pending.values().removeIf(p -> account.equals(p.target()));
    }

    // ---- 여러 노드 공유 상태 (317) ----

    /** 시험: withProfileLock 호출 수 */
    public int profileLocks;
    public final List<NodeEvent> nodeEvents = new java.util.ArrayList<>();
    private final List<Long> nodeEventTimes = new java.util.ArrayList<>();
    private long nextNodeEvent = 1;
    public final Map<String, StoredMatch> matches = new java.util.LinkedHashMap<>();
    /** 시험: 판 머리를 넣지 못하게 (DB 없는 옛 노드 흉내) */
    public boolean dropMatches;

    @Override
    public <T> T withProfileLock(String id, java.util.function.Supplier<T> body) {
        synchronized (this) {
            profileLocks++;
        }
        return body.get();
    }

    @Override
    public synchronized boolean putProfileAddAudit(String id, long rev, String data, long now, Audit a, String node) {
        if (!addAudit(a, node)) {
            return false;
        }
        StoredProfile old = profiles.get(id);
        if (old != null && old.rev() >= rev) {
            audits.remove(akey(a.matchId(), a.seat()));
            throw new IllegalStateException("profile rev conflict");
        }
        profiles.put(id, new StoredProfile(rev, data));
        return true;
    }

    @Override
    public synchronized void addNodeEvent(String kind, String account, String node, long now) {
        nodeEvents.add(new NodeEvent(nextNodeEvent++, kind, account, node));
        nodeEventTimes.add(now);
    }

    @Override
    public synchronized List<NodeEvent> nodeEvents(long afterId, String node, int limit) {
        return nodeEvents.stream().filter(e -> e.id() > afterId && !e.node().equals(node)).limit(limit).toList();
    }

    @Override
    public synchronized long lastNodeEventId() {
        return nextNodeEvent - 1;
    }

    @Override
    public synchronized void purgeNodeEvents(long before) {
        for (int i = nodeEvents.size() - 1; i >= 0; i--) {
            if (nodeEventTimes.get(i) < before) {
                nodeEvents.remove(i);
                nodeEventTimes.remove(i);
            }
        }
    }

    @Override
    public synchronized boolean addMatch(StoredMatch m) {
        if (dropMatches) {
            return true;
        }
        return matches.putIfAbsent(m.id(), m) == null;
    }

    @Override
    public synchronized boolean endMatch(String id, long now, String log) {
        StoredMatch m = matches.get(id);
        if (m == null || m.endedAt() != null) {
            return false;
        }
        matches.put(id, new StoredMatch(m.id(), m.node(), m.version(), m.solo(), m.friend(), m.difficulty(), m.config(),
                m.accounts(), m.startedAt(), now, log, m.dailyDay()));
        return true;
    }

    @Override
    public synchronized StoredMatch loadMatch(String id) {
        return matches.get(id);
    }

    @Override
    public synchronized void deleteMatch(String id) {
        matches.remove(id);
    }

    @Override
    public synchronized int purgeMatches(long before) {
        int n = matches.size();
        matches.values().removeIf(m -> m.startedAt() < before);
        return n - matches.size();
    }

    @Override
    public synchronized boolean claimLease(String name, long now, long until) {
        Long cur = iapState.get(name);
        if (cur != null && cur >= now) {
            return false;
        }
        iapState.put(name, until);
        return true;
    }
}
