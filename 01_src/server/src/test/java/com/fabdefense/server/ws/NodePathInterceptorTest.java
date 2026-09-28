package com.fabdefense.server.ws;

import static org.junit.jupiter.api.Assertions.*;

import org.junit.jupiter.api.Test;

/** 248 §4-2 */
class NodePathInterceptorTest {
    @Test
    void acceptsOwnNodeAndPlainPath() {
        NodePathInterceptor n = new NodePathInterceptor("n1");
        assertTrue(n.accepts("/ws"));
        assertTrue(n.accepts("/ws/n/n1"));
        assertFalse(n.accepts("/ws/n/n2"));
        assertFalse(n.accepts("/ws/n/n1/x"));
        assertFalse(n.accepts("/ws/n/"));
    }

    @Test
    void singleNodeRejectsAllNodePaths() {
        NodePathInterceptor n = new NodePathInterceptor(null);
        assertTrue(n.accepts("/ws"));
        assertFalse(n.accepts("/ws/n/n1"));
    }
}
