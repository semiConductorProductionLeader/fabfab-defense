package com.fabdefense.server.ws;

/**
 * 연결 하나의 받기 조각 잇기 (구현사항 209 §2). 받기 버퍼(64KB)보다 큰 메시지는 조각으로 온다.
 * 최대 크기(글자 수)를 넘으면 모으던 것을 버리고 그 메시지의 남은 조각도 거절한다.
 */
final class MessageAssembler {
    /** 최대 크기를 넘은 메시지 → 연결을 1009로 닫는다 */
    static final class TooBig extends Exception {
        TooBig() {
            super("message too big", null, false, false);
        }
    }

    private final int maxChars;
    private final StringBuilder parts = new StringBuilder();
    private boolean overflowed;

    MessageAssembler(int maxChars) {
        this.maxChars = maxChars;
    }

    /** 조각 하나. 마지막 조각이면 메시지 전체, 아니면 null */
    String add(String part, boolean last) throws TooBig {
        if (overflowed || parts.length() + part.length() > maxChars) {
            parts.setLength(0);
            parts.trimToSize();
            overflowed = !last;
            throw new TooBig();
        }
        if (last && parts.isEmpty()) {
            return part;
        }
        parts.append(part);
        if (!last) {
            return null;
        }
        String whole = parts.toString();
        parts.setLength(0);
        parts.trimToSize(); // 큰 메시지 뒤에 연결마다 큰 버퍼가 남지 않게
        return whole;
    }

    /** 모으고 있는 글자 수 */
    int pending() {
        return parts.length();
    }
}
