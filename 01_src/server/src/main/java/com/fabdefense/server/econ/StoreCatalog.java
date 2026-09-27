package com.fabdefense.server.econ;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Map;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 게임 상품 id ↔ 스토어 상품 id (구현사항 215 §2). 클라이언트와 같은 data/store_products.json을 읽는다.
 */
public final class StoreCatalog {
    /**
     * type: consumable / non_consumable / non_renewing (애플 비갱신 구독, 215 §2).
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
    private final Map<String, Entry> byId = new LinkedHashMap<>();

    public StoreCatalog(String bundleId, Map<String, Entry> entries) {
        this.bundleId = bundleId;
        byId.putAll(entries);
    }

    public static StoreCatalog load(Path dataDir) {
        try {
            JsonNode root = JsonMapper.builder().build().readTree(Files.readString(dataDir.resolve("store_products.json")));
            Map<String, Entry> m = new LinkedHashMap<>();
            for (JsonNode p : root.get("products")) {
                String type = p.get("type").asString();
                if (!TYPES.contains(type)) {
                    throw new IllegalStateException("store_products.json: bad type " + type);
                }
                Entry e = new Entry(p.get("id").asString(), p.get("store_id").asString(), type);
                m.put(e.id(), e);
            }
            return new StoreCatalog(root.get("bundle_id").asString(), m);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    public String bundleId() {
        return bundleId;
    }

    /** 없으면 null */
    public Entry entry(String productId) {
        return byId.get(productId);
    }

    /** 없으면 null */
    public String storeId(String productId) {
        Entry e = byId.get(productId);
        return e == null ? null : e.storeId();
    }
}
