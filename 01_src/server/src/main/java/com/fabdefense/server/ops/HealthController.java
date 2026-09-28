package com.fabdefense.server.ops;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/** 살아 있음 확인 (구현사항 238 §5): compose 헬스체크·외부 감시용. 계정·DB를 보지 않는다 */
@RestController
public class HealthController {
    @GetMapping("/healthz")
    public String health() {
        return "ok";
    }
}
