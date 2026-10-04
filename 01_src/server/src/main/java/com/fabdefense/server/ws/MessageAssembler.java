package com.fabdefense.server.ws;

import java.util.concurrent.atomic.AtomicLong;

/**
 * 연결 하나의 받기 조각 잇기 (구현사항 209 §2, 287 §1-1). 받기 버퍼(8K 글자)보다 큰 메시지는 조각으로 온다.
 * 최대 크기(글자 수, 연결 상태에 따라 부를 때마다 받는다)를 넘으면 모으던 것을 버리고 그 메시지의 남은 조각도 거절한다.
 * 모으는 중인 글자는 노드 전체 몫(budget)에서 빌린다: 몫이 모자라면 Busy (연결을 1013으로 닫는다). 닫히면 release.
 */
final class MessageAssembler {
    /** 최대 크기를 넘은 메시지 → 연결을 1009로 닫는다 */
    static final class TooBig extends Exception {
        TooBig() {
            super("message too big", null, false, false);
        }
    }

    /** 노드 전체 모으기 몫이 모자람 → 연결을 1013으로 닫는다 */
    static final class Busy extends Exception {
        Busy() {
            super("assembly budget exhausted", null, false, false);
        }
    }

    /** 노드 전체 모으기 몫 (남은 글자 수) */
    static final class Budget {
        private final AtomicLong left;
        private final long total;

        Budget(long chars) {
            this.total = chars;
            this.left = new AtomicLong(chars);
        }

        boolean borrow(long n) {
            if (left.addAndGet(-n) < 0) {
                left.addAndGet(n);
                return false;
            }
            return true;
        }

        void giveBack(long n) {
            left.addAndGet(n);
        }

        long left() {
            return left.get();
        }

        long total() {
            return total;
        }
    }

    private final Budget budget;
    private final StringBuilder parts = new StringBuilder();
    private boolean overflowed;
    /** 몫에서 빌린 글자 수 (= parts.length()) */
    private long borrowed;

    MessageAssembler(Budget budget) {
        this.budget = budget;
    }

    /** 조각 하나. 마지막 조각이면 메시지 전체, 아니면 null. maxChars = 이 연결의 지금 최대 */
    synchronized String add(String part, boolean last, int maxChars) throws TooBig, Busy {
        if (overflowed || parts.length() + part.length() > maxChars) {
            clear();
            overflowed = !last;
            throw new TooBig();
        }
        if (last && parts.isEmpty()) {
            return part;
        }
        if (!budget.borrow(part.length())) {
            clear();
            throw new Busy();
        }
        borrowed += part.length();
        parts.append(part);
        if (!last) {
            return null;
        }
        String whole = parts.toString();
        clear();
        return whole;
    }

    /** 연결이 닫힘: 빌린 몫을 돌려준다 */
    synchronized void release() {
        clear();
    }

    private void clear() {
        parts.setLength(0);
        parts.trimToSize(); // 큰 메시지 뒤에 연결마다 큰 버퍼가 남지 않게
        budget.giveBack(borrowed);
        borrowed = 0;
    }

    /** 모으고 있는 글자 수 */
    synchronized int pending() {
        return parts.length();
    }
}
