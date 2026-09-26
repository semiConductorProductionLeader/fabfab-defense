package com.fabdefense.server.auth;

import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.jwk.source.JWKSource;
import com.nimbusds.jose.jwk.source.JWKSourceBuilder;
import com.nimbusds.jose.proc.BadJOSEException;
import com.nimbusds.jose.proc.JWSVerificationKeySelector;
import com.nimbusds.jose.proc.SecurityContext;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.proc.DefaultJWTClaimsVerifier;
import com.nimbusds.jwt.proc.DefaultJWTProcessor;
import java.net.MalformedURLException;
import java.net.URI;
import java.text.ParseException;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * OIDC ID 토큰 검사 (181 §2): RS256 서명(제공자 JWKS), iss, aud, exp(오차 60초), sub.
 * nonce 비교는 부르는 쪽(SocialLogin)이 한다. 가짜 토큰은 fakeTokens이고 그 제공자에 실제 설정이 없을 때만.
 */
public final class OidcVerifier implements IdTokenVerifier {
    public static final String GOOGLE = "google";
    public static final String APPLE = "apple";
    public static final int MAX_SUBJECT = 255;

    /** 제공자 하나: 받는 iss들, 받는 aud(우리 클라이언트 id)들, 공개 키 */
    public record Provider(Set<String> issuers, Set<String> audiences, JWKSource<SecurityContext> keys) {
    }

    private record Checker(Provider provider, DefaultJWTProcessor<SecurityContext> processor) {
    }

    private final Map<String, Checker> checkers = new HashMap<>();
    private final boolean fakeTokens;

    public OidcVerifier(Map<String, Provider> providers, boolean fakeTokens) {
        this.fakeTokens = fakeTokens;
        providers.forEach((name, p) -> {
            DefaultJWTProcessor<SecurityContext> proc = new DefaultJWTProcessor<>();
            proc.setJWSKeySelector(new JWSVerificationKeySelector<>(JWSAlgorithm.RS256, p.keys()));
            // nimbus가 contains(null)을 부른다: 불변 Set은 NPE라 HashSet으로
            proc.setJWTClaimsSetVerifier(new DefaultJWTClaimsVerifier<>(new HashSet<>(p.audiences()), null,
                    new HashSet<>(Set.of("iss", "sub", "aud", "exp")), null));
            checkers.put(name, new Checker(p, proc));
        });
    }

    /** 설정의 클라이언트 id가 있는 제공자만 켠다. 공개 키는 제공자 주소에서 받아 캐시한다 */
    public static OidcVerifier fromProperties(AuthProperties props) {
        Map<String, Provider> providers = new HashMap<>();
        Set<String> google = ids(props.googleClientIds());
        if (!google.isEmpty()) {
            providers.put(GOOGLE, new Provider(Set.of("https://accounts.google.com", "accounts.google.com"), google,
                    remote("https://www.googleapis.com/oauth2/v3/certs")));
        }
        Set<String> apple = ids(props.appleClientIds());
        if (!apple.isEmpty()) {
            providers.put(APPLE, new Provider(Set.of("https://appleid.apple.com"), apple,
                    remote("https://appleid.apple.com/auth/keys")));
        }
        return new OidcVerifier(providers, props.fakeTokens());
    }

    private static Set<String> ids(List<String> list) {
        return list == null ? Set.of()
                : Set.copyOf(list.stream().map(String::trim).filter(s -> !s.isEmpty()).toList());
    }

    private static JWKSource<SecurityContext> remote(String url) {
        try {
            return JWKSourceBuilder.<SecurityContext>create(URI.create(url).toURL()).retrying(true).build();
        } catch (MalformedURLException e) {
            throw new IllegalArgumentException(e);
        }
    }

    @Override
    public Verified verify(String provider, String idToken) throws AuthFailure {
        // 실제 클라이언트 id가 있는 제공자는 가짜를 받지 않는다: 가짜 sub로 진짜 외부 계정을 가로채지 못하게 (최종 리뷰 I1)
        if (fakeTokens && idToken.startsWith("fake:") && !checkers.containsKey(provider)) {
            String[] parts = idToken.split(":", 3);
            if (parts.length != 3 || parts[1].isEmpty() || parts[1].length() > MAX_SUBJECT) {
                throw new AuthFailure("BAD_TOKEN");
            }
            return new Verified(provider, parts[1], parts[2]);
        }
        Checker c = checkers.get(provider);
        if (c == null) {
            throw new AuthFailure("PROVIDER_OFF");
        }
        JWTClaimsSet claims;
        try {
            claims = c.processor().process(idToken, null);
        } catch (ParseException | BadJOSEException | JOSEException e) {
            throw new AuthFailure("BAD_TOKEN");
        }
        String sub = claims.getSubject();
        if (!c.provider().issuers().contains(claims.getIssuer()) || sub == null || sub.isEmpty()
                || sub.length() > MAX_SUBJECT) {
            throw new AuthFailure("BAD_TOKEN");
        }
        Object nonce = claims.getClaim("nonce");
        return new Verified(provider, sub, nonce instanceof String s ? s : null);
    }
}
