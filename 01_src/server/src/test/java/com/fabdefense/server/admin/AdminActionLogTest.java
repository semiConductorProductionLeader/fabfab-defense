package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;

/** 305 §3-1: admin_audit 쓰기·최신부터·before 쪽 나누기·긴 글 자름 (H2, PostgreSQL은 하위 클래스) */
class AdminActionLogTest {
    static int db;

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:adminaction" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        return h2;
    }

    static AdminActionLog.Row row(long at, String action, String detail, int status) {
        return new AdminActionLog.Row(0, at, "n1", "abcdef012345", "port", "127.0.0.1", "POST", "/admin/mail",
                action, "all", detail, status);
    }

    @Test
    void writeListNewestFirstAndPage() {
        DataSource ds = newDataSource();
        AdminActionLog s = new AdminActionLog(ds);
        new AdminActionLog(ds); // 두 번 만들어도 된다
        assertTrue(s.list(null, 50).isEmpty());
        for (int i = 1; i <= 5; i++) {
            s.write(row(1000 + i, "a" + i, "d" + i, 200));
        }
        List<AdminActionLog.Row> all = s.list(null, 50);
        assertEquals(List.of("a5", "a4", "a3", "a2", "a1"), all.stream().map(AdminActionLog.Row::action).toList());
        AdminActionLog.Row top = all.get(0);
        assertEquals(1005, top.atMs());
        assertEquals("n1", top.node());
        assertEquals("abcdef012345", top.actor());
        assertEquals("port", top.via());
        assertEquals("127.0.0.1", top.ip());
        assertEquals("POST", top.method());
        assertEquals("/admin/mail", top.path());
        assertEquals("all", top.target());
        assertEquals("d5", top.detail());
        assertEquals(200, top.status());
        List<AdminActionLog.Row> first = s.list(null, 2);
        assertEquals(List.of("a5", "a4"), first.stream().map(AdminActionLog.Row::action).toList());
        List<AdminActionLog.Row> next = s.list(first.get(1).id(), 2);
        assertEquals(List.of("a3", "a2"), next.stream().map(AdminActionLog.Row::action).toList());
        assertEquals(List.of("a1"), s.list(next.get(1).id(), 2).stream().map(AdminActionLog.Row::action).toList());
        assertEquals(5, s.list(null, 999).size(), "200까지로 줄임");
        assertEquals(1, s.list(null, 0).size(), "1 이상");
    }

    @Test
    void cutsLongTextAndNulls() {
        AdminActionLog s = new AdminActionLog(newDataSource());
        String longDetail = "가".repeat(1500);
        s.write(new AdminActionLog.Row(0, 1, null, "0123456789abcdefXYZ", "port", "1".repeat(100), "DELETE",
                "/admin/" + "x".repeat(300), "y".repeat(60), "t".repeat(100), longDetail, 404));
        AdminActionLog.Row r = s.list(null, 1).get(0);
        assertEquals("", r.node());
        assertEquals("0123456789abcdef", r.actor());
        assertEquals(1000, r.detail().length());
        assertEquals(200, r.path().length());
        assertEquals(48, r.action().length());
        assertEquals(64, r.target().length());
        assertEquals(64, r.ip().length());
        assertEquals(404, r.status());
        // 서로게이트 쌍을 반으로 자르지 않는다
        assertEquals("ab", AdminActionLog.cut("ab😀", 3));
        assertEquals("ab😀", AdminActionLog.cut("ab😀", 4));
        assertEquals("", AdminActionLog.cut(null, 3));
    }
}
