package com.fabdefense.server.econ;

import com.fabdefense.server.store.JdbcDataSetStore;
import java.nio.file.Path;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * 데이터 핫 업데이트 연결 (구현사항 329 §3): 켤 때 이 노드 데이터 묶음을 장부(data_sets)에 넣고 Economy에 건다
 * (welcome.data·data_get·다른 버전 재생). 다른 버전 데이터는 임시 폴더(운영 컨테이너 /tmp tmpfs)/fd-data/&lt;pid&gt;에 푼다
 * (한 기계에서 서버 둘이 돌아도 — 개발·클러스터 확인 — 서로 지우지 않게)
 */
@Configuration
public class DataSetConfig {
    private static final Logger log = LoggerFactory.getLogger(DataSetConfig.class);

    @Bean
    public DataSets dataSets(Economy economy, EconProperties econ, DataSource dataSource) {
        DataSets.Bundle own = DataSets.fromDir(Path.of(econ.dataDir()));
        DataSets ds = new DataSets(new JdbcDataSetStore(dataSource), own,
                Path.of(System.getProperty("java.io.tmpdir"), "fd-data", Long.toString(ProcessHandle.current().pid())),
                () -> System.nanoTime() / 1_000_000);
        economy.setDataSets(ds);
        log.info("데이터 장부: 이 노드 {} (묶음 {}자), 장부 버전 {}", own.version(), own.z().length(), ds.versions());
        return ds;
    }
}
