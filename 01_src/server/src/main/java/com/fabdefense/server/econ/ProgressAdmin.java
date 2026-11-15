package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 운영자 진행 초기화·프리셋 규칙 (구현사항 295 §3). 순수 함수 — 잠금·저장·밀어 주기는 Economy.adminRewrite.
 * 남기는 것: 결제로 얻은 권리(광고 건너뛰기·스타터 팩 구매 표시·이번 시즌 패스 프리미엄·전용 이모트·지난 시즌 프리미엄 기록),
 * 계정 표시(닉네임·이름 창 봄·튜토리얼 보상 받음), 받은 우편, 오늘 셈(광고·일일 상점·하루 첫 판/승리·출석한 날).
 * 처음으로: 재화(start_profile)·카드·유닛 레벨·설비·패스 경험치와 받은 단계·출석 횟수·웨이퍼(가득).
 */
public final class ProgressAdmin {
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private ProgressAdmin() {
    }

    /** 깊은 사본 (저장 모양을 한 번 거친다) */
    static ProfileDoc copy(ProfileDoc p) {
        return ProfileDoc.fromJson(JSON.valueToTree(p.toMap()));
    }

    /** 진행 초기화 (295 §3-1). old는 바꾸지 않는다 */
    public static ProfileDoc reset(ProfileDoc src, MetaData d, long now) {
        ProfileDoc old = copy(src);
        MetaRules.refreshPass(old, d, now); // 지난 시즌 프리미엄은 여기서 끝난다 (premium_history로)
        ProfileDoc p = ProfileDoc.start(d);
        // 결제로 얻은 권리
        p.adFree = old.adFree;
        p.starterPackBought = old.starterPackBought;
        p.passSeason = old.passSeason;
        p.passPremium = old.passPremium;
        p.emotes = new ArrayList<>(old.emotes);
        p.premiumHistory = new ArrayList<>(old.premiumHistory);
        // 계정 표시
        p.tutorialRewarded = old.tutorialRewarded;
        p.nickA = old.nickA;
        p.nickN = old.nickN;
        p.nickNum = old.nickNum;
        p.nickIntroSeen = old.nickIntroSeen;
        p.mailClaimed = new ArrayList<>(old.mailClaimed);
        // 오늘 셈 (같은 날 다시 받지 않게 — 날이 바뀌면 저절로 처음)
        p.adsDay = old.adsDay;
        p.adCounts = new LinkedHashMap<>(old.adCounts);
        p.dailyDay = old.dailyDay;
        p.dailyBought = new ArrayList<>(old.dailyBought);
        p.dailyRefresh = old.dailyRefresh;
        p.firstMatchDay = old.firstMatchDay;
        p.firstWinDay = old.firstWinDay;
        p.attendanceDay = old.attendanceDay;
        p.dailyFreeDay = old.dailyFreeDay; // 오늘의 도전 무료 판 (340 §1)
        // 처음으로: 패스 경험치·받은 단계는 ProfileDoc 기본(0·빈 목록), 출석 횟수 0, 웨이퍼 −1(가득)
        return p;
    }

    /** 프리셋 적용 (295 §3-2): 초기화 위에 프리셋 값. 튜토리얼은 끝낸 계정으로 */
    public static ProfileDoc applyPreset(ProfileDoc old, ProgressPresets.Preset preset, MetaData d, long now) {
        ProfileDoc p = reset(old, d, now);
        p.gold = preset.gold();
        p.diamonds = preset.diamonds();
        p.cores = preset.cores();
        p.unitLevels.putAll(preset.unitLevels());
        p.cards.putAll(preset.cards());
        p.facilityLevels.putAll(preset.facilityLevels());
        p.facilityShards.putAll(preset.facilityShards());
        p.attendanceCount = preset.attendanceCount();
        p.tutorialRewarded = true;
        if (preset.passPremium()) {
            MetaRules.refreshPass(p, d, now);
            p.passPremium = true; // 운영자가 준 이번 시즌 프리미엄 (결제 줄 없음 — 환불 회수 대상 아님)
        }
        return p;
    }

    /** 운영자 페이지 요약 (295 §2). p는 읽기만 (패스·웨이퍼 계산은 사본에서) */
    public static Map<String, Object> summary(ProfileDoc src, MetaData d, long now) {
        ProfileDoc p = copy(src);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("gold", p.gold);
        m.put("diamonds", p.diamonds);
        m.put("cores", p.cores);
        m.put("wafers", MetaRules.waferCount(p, d, now));
        List<Double> avg = new ArrayList<>();
        List<Long> cardsByGrade = new ArrayList<>();
        for (int g = 0; g < 5; g++) {
            List<MetaData.Unit> us = d.unitsOfGrade(g);
            long sum = 0;
            long cards = 0;
            for (MetaData.Unit u : us) {
                sum += p.unitLevel(u.id());
                cards += p.cardCount(u.id());
            }
            avg.add(us.isEmpty() ? 0.0 : Math.round(sum * 10.0 / us.size()) / 10.0);
            cardsByGrade.add(cards);
        }
        m.put("grade_avg", avg);
        m.put("cards_by_grade", cardsByGrade);
        List<Map<String, Object>> legends = new ArrayList<>();
        String top = null;
        long topLv = 0;
        for (MetaData.Unit u : d.unitsOfGrade(4)) {
            long lv = p.unitLevel(u.id());
            Map<String, Object> l = new LinkedHashMap<>();
            l.put("id", u.id());
            l.put("level", lv);
            l.put("cards", p.cardCount(u.id()));
            legends.add(l);
            if (lv > topLv) {
                topLv = lv;
                top = u.id();
            }
        }
        m.put("legends", legends);
        m.put("legend_top", top);
        m.put("legend_top_level", topLv);
        m.put("legend_cards", cardsByGrade.get(4));
        m.put("facility_levels", new LinkedHashMap<>(p.facilityLevels));
        Map<String, Object> pass = new LinkedHashMap<>();
        pass.put("season", MetaRules.seasonIndex(d, now));
        pass.put("tier", MetaRules.passTier(p, d, now));
        pass.put("xp", p.passXp);
        pass.put("premium", MetaRules.hasPremium(p, d, now));
        pass.put("claimed_free", p.claimedFree.size());
        pass.put("claimed_premium", p.claimedPremium.size());
        m.put("pass", pass);
        m.put("ad_free", p.adFree);
        m.put("starter_pack_bought", p.starterPackBought);
        m.put("emotes", List.copyOf(p.emotes));
        m.put("tutorial_rewarded", p.tutorialRewarded);
        m.put("attendance_count", p.attendanceCount);
        return m;
    }
}
