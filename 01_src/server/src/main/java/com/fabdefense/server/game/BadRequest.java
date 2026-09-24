package com.fabdefense.server.game;

/** 메시지 형식 오류 → error BAD_REQUEST (구현사항 25 §4). */
public class BadRequest extends Exception {
    public BadRequest(String what) {
        super(what, null, false, false);
    }
}
