package com.fabdefense.server.econ;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 게임 상품 id ↔ 스토어 상품 id (구현사항 215 §2). 클라이언트와 같은 data/store_products.json을 읽는다.
 * 한 게임 상품에 스토어 상품이 여럿일 수 있다 (같은 id가 여러 줄, 215 §2-1): 맨 앞 줄을 팔고, 나머지는 받기만 한다
 * (예전에 팔던 것의 복원·끝나지 않은 거래). 지급은 게임 id로만 정하므로 어느 줄로 샀든 같다.
 */
public final class StoreCatalog {
    /**
     * type: consumable / non_consumable / non_renewing (애플 비갱신 구독 — 지금 쓰는 상품은 없다, 215 §2-3).
     * 구글은 셋 다 일회성 상품이고 non_consumable만 소비하지 않는다.
     */
    public record Entry(String id, String storeId, String type) {
        /** 애플 JWS의 type 값 */
        public String appleType() {
            return switch (type) {
                case "consumable" -> "Consumable";
                case "non_consumable" -> "Non-Consumable";
                case "non_renewing" -> "Non-Renewing Subscription";
                default -> throw new IllegalStateException(type);
            };
        }

        /** 구글: 지급 뒤 소비하나 (아니면 인정만) */
        public boolean consumable() {
            return !type.equals("non_consumable");
        }
    }

    static final java.util.Set<String> TYPES = java.util.Set.of("consumable", "non_consumable", "non_renewing");

    private final String bundleId;
    private final Map<String, List<Entry>> byId = new LinkedHashMap<>();

    public StoreCatalog(String bundleId, List<Entry> entries) {
        this.bundleId = bundleId;
        java.util.Set<String> storeIds = new java.util.HashSet<>();
        for (Entry e : entries) {
            if (!storeIds.add(e.storeId())) {
                throw new IllegalStateException("store_products.json: duplicate store_id " + e.storeId());
            }
            byId.computeIfAbsent(e.id(), k -> new ArrayList<>()).add(e);
        }
    }

    public static StoreCatalog load(Path dataDir) {
        try {
            JsonNode root = JsonMapper.builder().build().readTree(Files.readString(dataDir.resolve("store_products.json")));
            List<Entry> m = new ArrayList<>();
            for (JsonNode p : root.get("products")) {
                String type = p.get("type").asString();
                if (!TYPES.contains(type)) {
                    throw new IllegalStateException("store_products.json: bad type " + type);
                }
                Entry e = new Entry(p.get("id").asString(), p.get("store_id").asString(), type);
                m.add(e);
            }
            return new StoreCatalog(root.get("bundle_id").asString(), m);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    public String bundleId() {
        return bundleId;
    }

    /** 파는 줄 (맨 앞). 없으면 null */
    public Entry entry(String productId) {
        List<Entry> l = byId.get(productId);
        return l == null ? null : l.get(0);
    }

    /** 이 게임 상품으로 받는 스토어 상품 모두 (파는 줄이 맨 앞). 없으면 빈 목록 */
    public List<Entry> entries(String productId) {
        return byId.getOrDefault(productId, List.of());
    }

    /** 파는 스토어 id. 없으면 null */
    public String storeId(String productId) {
        Entry e = entry(productId);
        return e == null ? null : e.storeId();
    }
}
