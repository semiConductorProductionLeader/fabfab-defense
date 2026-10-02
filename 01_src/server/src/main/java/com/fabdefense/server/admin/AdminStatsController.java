package com.fabdefense.server.admin;

import com.fabdefense.server.econ.EconProperties;
import com.fabdefense.server.telemetry.PlayStats;
import jakarta.servlet.http.HttpServletRequest;
import java.util.Map;
import javax.sql.DataSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * 운영자 지표 (구현사항 262 §5): DAU·잔존·튜토리얼 깔때기·웨이브·모드·매칭·버전. 보호는 AdminGuard (258 §3-2).
 * 하루는 광고 하루와 같은 KST (econ.ad-day-offset-minutes).
 */
@RestController
public class AdminStatsController {
    private final AdminGuard guard;
    private final PlayStats stats;

    @Autowired
    public AdminStatsController(DataSource ds, AdminProperties props, EconProperties econ) {
        this(new PlayStats(ds, System::currentTimeMillis, econ.adDayOffsetMinutes()), props);
    }

    AdminStatsController(PlayStats stats, AdminProperties props) {
        this.guard = new AdminGuard(props);
        this.stats = stats;
    }

    @GetMapping("/admin/stats")
    public ResponseEntity<Map<String, Object>> stats(HttpServletRequest req,
            @RequestParam(name = "days", required = false) String daysParam) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        // 숫자 바꾸기는 보호 뒤에 (보호 앞에서 400을 내지 않게)
        int days;
        try {
            days = daysParam == null || daysParam.isEmpty() ? PlayStats.DEFAULT_DAYS : Integer.parseInt(daysParam);
        } catch (NumberFormatException e) {
            days = -1;
        }
        if (days < 1 || days > PlayStats.MAX_DAYS) {
            return ResponseEntity.badRequest().body(Map.of("error", "days"));
        }
        return ResponseEntity.ok(stats.compute(days));
    }
}
