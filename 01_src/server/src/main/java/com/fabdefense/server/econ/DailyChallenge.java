package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 오늘의 도전 (구현사항 340 §1~§3, 342 §2-1): 날짜 번호(KST, MetaRules.dailyIndex)만으로 시드·수정자 둘·고정 레벨을 정한다.
 * 저장하지 않는다 — 같은 날이면 모든 노드가 같은 값. 수정자 효과는 클라이언트 Sim(DailyRules.gd)에 있고 서버는 id만 config에 넣는다.
 * 새 id를 더하려면 그 id를 아는 앱이 먼저 나가야 한다 (옛 앱은 모르는 id를 버려 재생과 어긋난다).
 */
public final class DailyChallenge {
    /** 좋은 것 · 나쁜 것 (340 §2 표 — DailyRules.gd GOOD·BAD와 같은 id) */
    public static final List<String> GOOD = List.of("rich_start", "cheap_slots", "fat_bounty", "lucky_slots");
    public static final List<String> BAD = List.of("tough_enemies", "pricey_slots", "thin_bounty", "short_fuse",
            "tight_counter", "fast_waves");
    /** 같은 값을 건드려 같은 날 나오지 않는 짝 [좋음, 나쁨] */
    static final List<List<String>> CLASH = List.of(List.of("cheap_slots", "pricey_slots"),
            List.of("fat_bounty", "thin_bounty"));
    /** 나올 수 있는 [좋음, 나쁨] — GOOD × BAD 차례, 부딪히는 짝 뺌 (22가지) */
    public static final List<List<String>> PAIRS = pairs();
    /** 등급(커먼~전설)마다 유닛 영구 레벨 (340 §1: 무과금 7일 프리셋 반올림) */
    public static final List<Long> LEVELS_BY_GRADE = List.of(6L, 5L, 5L, 4L, 2L);
    /** daily_info 순위표 줄 수 */
    public static final int TOP = 50;

    /** dailyPick 칸 번호 — 일일 상점 칸(0~)과 겹치지 않게 */
    static final int SEED_SLOT = 101;
    static final int SHUFFLE_SLOT = 300;
    static final long DAY_SEC = 86400;

    private DailyChallenge() {
    }

    private static List<List<String>> pairs() {
        List<List<String>> out = new ArrayList<>();
        for (String g : GOOD) {
            for (String b : BAD) {
                List<String> p = List.of(g, b);
                if (!CLASH.contains(p)) {
                    out.add(p);
                }
            }
        }
        return List.copyOf(out);
    }

    /** 그날의 판 씨앗 1 … 2147483646 (혼자 하기 solo_start와 같은 범위) */
    public static long seed(long day) {
        return 1 + MetaRules.dailyPick(day, SEED_SLOT, 2147483646);
    }

    /**
     * 그날의 [좋음, 나쁨]. 22일을 한 바퀴로 짝을 모두 한 번씩 섞어 낸다 (바퀴 안에서 겹치지 않음). 바퀴 첫날이 앞 바퀴 끝날과 같으면
     * 바퀴 안 1·2번째를 바꾼다 → 이어진 이틀이 같은 짝인 날이 없다
     */
    public static List<String> modifiers(long day) {
        int n = PAIRS.size();
        long cycle = Math.floorDiv(day, n);
        int pos = (int) Math.floorMod(day, (long) n);
        int[] cur = shuffle(cycle, n);
        if (cur[0] == shuffle(cycle - 1, n)[n - 1]) {
            int t = cur[0];
            cur[0] = cur[1];
            cur[1] = t;
        }
        return PAIRS.get(cur[pos]);
    }

    /** 바퀴 번호 → 0 … n−1 섞은 차례 (피셔–예이츠, dailyPick으로) */
    static int[] shuffle(long cycle, int n) {
        int[] a = new int[n];
        for (int i = 0; i < n; i++) {
            a[i] = i;
        }
        for (int k = n - 1; k > 0; k--) {
            int j = MetaRules.dailyPick(cycle, SHUFFLE_SLOT + k, k + 1);
            int t = a[k];
            a[k] = a[j];
            a[j] = t;
        }
        return a;
    }

    /** 그날이 끝나는 때 (다음 KST 0시, 밀리초) */
    public static long endsAtMs(long day, long offsetSec) {
        return ((day + 1) * DAY_SEC - offsetSec) * 1000;
    }

    /** 고정 레벨 {unit_id: 등급 레벨} — 내 강화와 상관없다 */
    public static Map<String, Long> unitLevels(MetaData d) {
        Map<String, Long> out = new LinkedHashMap<>();
        for (int g = 0; g < LEVELS_BY_GRADE.size(); g++) {
            for (MetaData.Unit u : d.unitsOfGrade(g)) {
                out.put(u.id(), LEVELS_BY_GRADE.get(g));
            }
        }
        return out;
    }

    /**
     * 그날의 판 설정 (340 §1·§5): 혼자 하기 맵·보통 난이도·설비 없음·고정 레벨·수정자. max_speed만 계정 권한 (배속 패스)
     */
    public static Map<String, Object> config(long day, MetaData d, long maxSpeed) {
        Map<String, Object> c = new LinkedHashMap<>();
        c.put("seed_value", seed(day));
        c.put("difficulty", 0);
        c.put("solo", true);
        c.put("facility_bonus", List.of(0L, 0L));
        c.put("max_speed", List.of(maxSpeed, (long) d.freeMaxSpeed()));
        c.put("unit_meta_levels", List.of(unitLevels(d), Map.of()));
        c.put("relic_levels", List.of(Map.of(), Map.of()));
        c.put("tutorial", false);
        c.put("modifiers", modifiers(day));
        return c;
    }
}
