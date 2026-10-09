package com.fabdefense.loadtest;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** 부하 테스트 인자 (207 §5): 명령(relay·verify) + --key value. 모르는 인자·빠진 필수 값은 오류 */
public final class LoadArgs {
    private static final Map<String, Map<String, String>> DEFAULTS = Map.of(
            "relay", defaults("url", null, "pairs", "50,100,200", "turns", "600", "ramp", "100",
                    "rest-sec", "5", "version", "load-test", "out", null, "server-stats", null,
                    // 바뀜 1: 봇마다 메타·텔레메트리·판 결과 (0 = 끔), DB 자원 표본 파일
                    "meta-sec", "0", "db-stats", null),
            "verify", defaults("recording", null, "godot", null, "client-dir", null, "threads", "1,2,4",
                    "count", "0", "match-minutes", "20", "timeout-ms", "120000", "out", null));
    private static final Map<String, List<String>> REQUIRED = Map.of(
            "relay", List.of("url"),
            "verify", List.of("recording", "godot", "client-dir"));

    private final String command;
    private final Map<String, String> values;

    private LoadArgs(String command, Map<String, String> values) {
        this.command = command;
        this.values = values;
    }

    public static LoadArgs parse(String[] args) {
        if (args.length == 0 || !DEFAULTS.containsKey(args[0])) {
            throw new IllegalArgumentException("usage: relay|verify [--key value]...");
        }
        String cmd = args[0];
        Map<String, String> v = new LinkedHashMap<>(DEFAULTS.get(cmd));
        for (int i = 1; i < args.length; i += 2) {
            String k = args[i];
            if (!k.startsWith("--") || !v.containsKey(k.substring(2))) {
                throw new IllegalArgumentException("unknown argument: " + k);
            }
            if (i + 1 >= args.length) {
                throw new IllegalArgumentException("missing value: " + k);
            }
            v.put(k.substring(2), args[i + 1]);
        }
        for (String k : REQUIRED.get(cmd)) {
            if (v.get(k) == null) {
                throw new IllegalArgumentException("--" + k + " is required");
            }
        }
        return new LoadArgs(cmd, v);
    }

    public String command() {
        return command;
    }

    public String string(String key) {
        return values.get(key);
    }

    public int integer(String key) {
        try {
            return Integer.parseInt(values.get(key));
        } catch (NumberFormatException e) {
            throw new IllegalArgumentException("--" + key + " is not a number: " + values.get(key));
        }
    }

    public List<Integer> ints(String key) {
        List<Integer> out = new ArrayList<>();
        for (String s : values.get(key).split(",")) {
            try {
                out.add(Integer.parseInt(s.trim()));
            } catch (NumberFormatException e) {
                throw new IllegalArgumentException("--" + key + " is not a number list: " + values.get(key));
            }
        }
        return out;
    }

    private static Map<String, String> defaults(String... kv) {
        Map<String, String> m = new LinkedHashMap<>();
        for (int i = 0; i < kv.length; i += 2) {
            m.put(kv[i], kv[i + 1]);
        }
        return m;
    }
}
