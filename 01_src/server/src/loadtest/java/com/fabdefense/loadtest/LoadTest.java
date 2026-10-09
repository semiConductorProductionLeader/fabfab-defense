package com.fabdefense.loadtest;

import com.fabdefense.server.econ.GodotReplayVerifier;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

/** 부하 테스트 시작점 (207 §5). 실행: tools/load_test.sh (./gradlew loadTest -Pargs="…") */
public final class LoadTest {
    /** 서버 기본 설정 econ.verify-threads (37 §3) */
    static final int SERVER_VERIFY_THREADS = 2;

    public static void main(String[] argv) throws Exception {
        LoadArgs a;
        try {
            a = LoadArgs.parse(argv);
        } catch (IllegalArgumentException e) {
            System.err.println(e.getMessage());
            System.exit(2);
            return;
        }
        if (a.command().equals("relay")) {
            relay(a);
        } else {
            verify(a);
        }
        System.exit(0);
    }

    static void relay(LoadArgs a) throws IOException {
        RelayScenario s = new RelayScenario(HttpClient.newHttpClient(), URI.create(a.string("url")), a.string("version"),
                a.integer("turns"), a.integer("ramp"), a.integer("meta-sec"));
        List<Integer> levels = a.ints("pairs");
        List<RelayResult> rs = new ArrayList<>();
        for (int i = 0; i < levels.size(); i++) {
            System.err.printf("[relay] 동시 판 %d (%d턴)…%n", levels.get(i), a.integer("turns"));
            rs.add(s.run(levels.get(i)));
            System.err.printf("[relay]   턴 왕복 p99 %.1fms%n", rs.getLast().turn().p99());
            if (rs.getLast().result().count() > 0) {
                System.err.printf("[relay]   메타 p99 %.0fms, 판 결과 p99 %.0fms%n", rs.getLast().meta().p99(),
                        rs.getLast().result().p99());
            }
            if (i + 1 < levels.size()) {
                sleep(a.integer("rest-sec") * 1000L);
            }
        }
        if (a.string("server-stats") != null) {
            rs = Report.withServerStats(rs, readSamples(Path.of(a.string("server-stats"))));
        }
        if (a.string("db-stats") != null) {
            rs = Report.withDbStats(rs, readSamples(Path.of(a.string("db-stats"))));
        }
        System.out.print(Report.relayTable(rs));
        System.out.println(Report.relayVerdict(rs));
        if (a.string("out") != null) {
            Files.writeString(Path.of(a.string("out")), Report.relayJson(rs));
        }
    }

    static void verify(LoadArgs a) throws IOException {
        String rec = Files.readString(Path.of(a.string("recording")));
        GodotReplayVerifier v = new GodotReplayVerifier(a.string("godot"), Path.of(a.string("client-dir")),
                a.integer("timeout-ms"));
        VerifyBench bench = new VerifyBench(v, rec);
        List<VerifyResult> rs = new ArrayList<>();
        for (int t : a.ints("threads")) {
            int count = a.integer("count") > 0 ? a.integer("count") : t * 3;
            System.err.printf("[verify] 동시 %d, %d번…%n", t, count);
            rs.add(bench.run(t, count));
        }
        String summary = Report.verifySummary(rs, a.integer("match-minutes"), SERVER_VERIFY_THREADS);
        System.out.print(Report.verifyTable(rs));
        System.out.println(summary);
        if (a.string("out") != null) {
            Files.writeString(Path.of(a.string("out")), Report.verifyJson(rs, summary));
        }
    }

    /** 줄마다 "유닉스ms cpu% rssKB" (load_test.sh가 ps로 적는다). 읽을 수 없는 줄은 건너뛴다 */
    static List<double[]> readSamples(Path p) throws IOException {
        List<double[]> out = new ArrayList<>();
        for (String line : Files.readAllLines(p)) {
            String[] f = line.trim().split("\\s+");
            if (f.length < 3) {
                continue;
            }
            try {
                out.add(new double[] {Double.parseDouble(f[0]), Double.parseDouble(f[1]), Double.parseDouble(f[2])});
            } catch (NumberFormatException e) {
                // ps가 서버 종료 순간에 빈 값을 낼 수 있다
            }
        }
        return out;
    }

    private static void sleep(long ms) {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
