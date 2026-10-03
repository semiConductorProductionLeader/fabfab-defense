package com.fabdefense.server.coupon;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.game.AccountStore;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.CorsRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** 쿠폰 연결 (구현사항 280 §3): 표·시도 제한·Economy에 걸기·웹 요청 CORS */
@Configuration
public class CouponConfig implements WebMvcConfigurer {
    private static final Logger log = LoggerFactory.getLogger(CouponConfig.class);

    private final CouponProperties props;
    private final DataSource dataSource;

    public CouponConfig(CouponProperties props, DataSource dataSource) {
        this.props = props;
        this.dataSource = dataSource;
    }

    @Bean
    public CouponStore couponStore(AccountStore accounts) {
        // accounts: accounts·mails 표가 먼저 있어야 한다 (우편함 지급)
        return new CouponStore(dataSource);
    }

    @Bean
    public Coupons coupons(CouponStore store, Economy economy) {
        Coupons c = new Coupons(store, new CouponLimiter(), System::currentTimeMillis);
        economy.setCoupons(c);
        log.info("쿠폰: 웹 요청 {} (출처 {})", props.webEnabled() ? "켬" : "끔", props.origins());
        return c;
    }

    /** 웹 쿠폰 쪽에서 오는 요청만 (280 §3-6). 쿠키·인증 없음 */
    @Override
    public void addCorsMappings(CorsRegistry registry) {
        if (props.origins().isEmpty()) {
            return;
        }
        registry.addMapping(CouponWebController.PATH)
                .allowedOrigins(props.origins().toArray(String[]::new))
                .allowedMethods("POST")
                .allowedHeaders("Content-Type")
                .allowCredentials(false)
                .maxAge(600);
    }
}
