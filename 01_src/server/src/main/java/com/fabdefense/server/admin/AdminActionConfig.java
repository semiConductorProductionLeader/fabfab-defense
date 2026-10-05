package com.fabdefense.server.admin;

import com.fabdefense.server.game.ClusterProperties;
import javax.sql.DataSource;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** 운영자 동작 기록 연결 (구현사항 305 §3): 표 admin_audit와 /admin/**에 거는 인터셉터 */
@Configuration
public class AdminActionConfig implements WebMvcConfigurer {
    private final AdminProperties props;
    private final ClusterProperties cluster;
    private final DataSource dataSource;

    public AdminActionConfig(AdminProperties props, ClusterProperties cluster, DataSource dataSource) {
        this.props = props;
        this.cluster = cluster;
        this.dataSource = dataSource;
    }

    @Bean
    public AdminActionLog adminActionLog() {
        return new AdminActionLog(dataSource);
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(new AdminActionInterceptor(adminActionLog(), new AdminGuard(props), cluster.nodeId(),
                System::currentTimeMillis)).addPathPatterns("/admin", "/admin/**");
    }
}
