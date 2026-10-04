package com.fabdefense.server.ops;

import java.net.Inet6Address;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.regex.Pattern;

/**
 * 제한에 쓰는 사용자 IP (구현사항 287 §1-3, 280 §3-6). 받은 주소가 루프백·사설 대역(게이트웨이·한 대 구성의 Caddy)이면
 * X-Forwarded-For의 마지막 값(Caddy가 본 주소, 숫자 주소일 때), 아니면 받은 주소. server.forward-headers-strategy는 끈 채로 둔다.
 * 제한의 열쇠는 bucket: IPv6는 /64로 묶는다 (한 집·한 기기가 받는 대역 — 주소를 바꿔 가며 피하지 못하게).
 * IP는 메모리 제한에만 쓰고 DB·로그에 남기지 않는다.
 */
public final class ClientIp {
    private static final Pattern NUMERIC = Pattern.compile("[0-9a-fA-F:.]+");
    /** IPv6 최대 글자 수 (IPv4 사상 포함) */
    private static final int MAX_LEN = 45;

    private ClientIp() {
    }

    /** remote = 받은 주소, xff = X-Forwarded-For 머리글 (없으면 null). 모르면 "?" */
    public static String resolve(String remote, String xff) {
        if (remote == null) {
            return "?";
        }
        if (proxy(remote) && xff != null && !xff.isBlank()) {
            String last = xff.substring(xff.lastIndexOf(',') + 1).strip();
            if (!last.isEmpty() && last.length() <= MAX_LEN && NUMERIC.matcher(last).matches()) {
                return last;
            }
        }
        return remote;
    }

    /** 제한 열쇠: IPv4는 그대로, IPv6는 앞 64비트 ("2001:db8:1:2::/64"). 숫자 주소가 아니면 그대로 */
    public static String bucket(String ip) {
        if (ip == null || ip.indexOf(':') < 0 || !NUMERIC.matcher(ip).matches()) {
            return ip;
        }
        try {
            InetAddress a = InetAddress.getByName(ip);
            if (!(a instanceof Inet6Address)) {
                return a.getHostAddress(); // IPv4 사상 주소 (::ffff:1.2.3.4)
            }
            byte[] b = a.getAddress();
            StringBuilder s = new StringBuilder();
            for (int i = 0; i < 8; i += 2) {
                s.append(Integer.toHexString(((b[i] & 0xff) << 8) | (b[i + 1] & 0xff))).append(':');
            }
            return s.append(":/64").toString();
        } catch (UnknownHostException e) {
            return ip;
        }
    }

    /** resolve + bucket */
    public static String key(String remote, String xff) {
        return bucket(resolve(remote, xff));
    }

    static boolean proxy(String addr) {
        if (!NUMERIC.matcher(addr).matches()) {
            return false;
        }
        try {
            InetAddress a = InetAddress.getByName(addr);
            return a.isLoopbackAddress() || a.isSiteLocalAddress();
        } catch (UnknownHostException e) {
            return false;
        }
    }
}
