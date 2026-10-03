package com.fabdefense.server.coupon;

import java.text.Normalizer;
import java.util.Locale;
import java.util.random.RandomGenerator;
import java.util.regex.Pattern;

/**
 * 쿠폰 코드 모양 (구현사항 280 §3-2): NFKC → 공백·하이픈류·밑줄 빼기 → 대문자 → [A-Z0-9]{4,20}.
 * 자동 코드는 헷갈리는 글자(0 O 1 I L)를 뺀 31자에서 12자.
 */
public final class CouponCodes {
    public static final int MIN = 4;
    public static final int MAX = 20;
    /** 입력 원문 한도 (앱 meta 문자열 한도와 같다, 37 §6) */
    public static final int MAX_RAW = 64;
    public static final String ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
    public static final int AUTO_LEN = 12;
    private static final Pattern DROP = Pattern.compile("[\\s\\p{Z}_\\-\\u2010\\u2011\\u2012\\u2013\\u2014\\u2212]+");
    private static final Pattern VALID = Pattern.compile("[A-Z0-9]{" + MIN + "," + MAX + "}");

    private CouponCodes() {
    }

    /** 정규화한 코드. 모양이 틀리면(빈 값·너무 김·다른 글자) null */
    public static String normalize(String raw) {
        if (raw == null || raw.length() > MAX_RAW) {
            return null;
        }
        String s = Normalizer.normalize(raw, Normalizer.Form.NFKC);
        s = DROP.matcher(s).replaceAll("").toUpperCase(Locale.ROOT);
        return VALID.matcher(s).matches() ? s : null;
    }

    public static String generate(RandomGenerator rng) {
        StringBuilder b = new StringBuilder(AUTO_LEN);
        for (int i = 0; i < AUTO_LEN; i++) {
            b.append(ALPHABET.charAt(rng.nextInt(ALPHABET.length())));
        }
        return b.toString();
    }

    /**
     * 보이는 모양 (280 §3-2): 자동 코드 길이(12자)면 4자마다 하이픈(ABCD-EFGH-JKMN), 아니면 그대로 —
     * 운영자가 정한 코드(FABFAB2026)를 잘라 보이지 않게
     */
    public static String display(String code) {
        if (code.length() != AUTO_LEN) {
            return code;
        }
        return code.substring(0, 4) + "-" + code.substring(4, 8) + "-" + code.substring(8);
    }
}
