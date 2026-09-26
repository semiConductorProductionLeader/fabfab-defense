#!/usr/bin/env python3
"""패스 창 단계 노드 (구현사항 183 §4).

assets/sprites/ui/pass_node_on.png  — 지나온 단계: 금색 젤리 동그라미
assets/sprites/ui/pass_node_off.png — 아직 안 온 단계: 회색 동그라미
둘 다 44×44 (도트 22×22를 2배 최근접). 화면에서는 88 (2배)로 그린다.
모양은 젤리 버튼(159 §2)과 같은 규칙: 짙은 남색 외곽선, 위쪽 광택, 아래 어두운 턱, 왼쪽 위 반짝이.
색은 게임 버튼 노랑(`f8d425`)·꺼짐 회색(`a4a8b2`)을 그대로 쓴다.

실행: python3 tools/art/make_pass_parts.py  (01_src/client에서)
"""
from PIL import Image

N = 22  # 도트
OUTLINE = (43, 45, 66, 255)  # UiTheme.INK 2b2d42


def mix(c, d, t):
    return tuple(round(c[i] * (1 - t) + d[i] * t) for i in range(3)) + (255,)


def node(face):
    face = face + (255,)
    light = mix(face, (255, 255, 255), 0.45)
    dark = mix(face, (40, 30, 70), 0.38)
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    px = img.load()
    c = (N - 1) / 2.0
    r_out = N / 2.0
    for y in range(N):
        for x in range(N):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5
            if d > r_out - 0.2:
                continue
            if d > r_out - 2.2:
                px[x, y] = OUTLINE
            elif y >= N - 6:
                px[x, y] = dark  # 아래 턱
            elif y <= 7 and d < r_out - 3.2:
                px[x, y] = light  # 위 광택
            else:
                px[x, y] = face
    # 반짝이
    for (x, y) in [(6, 5), (7, 5), (6, 6)]:
        px[x, y] = (255, 255, 255, 255)
    return img.resize((N * 2, N * 2), Image.NEAREST)


def main():
    node((248, 212, 37)).save("assets/sprites/ui/pass_node_on.png")
    node((164, 168, 178)).save("assets/sprites/ui/pass_node_off.png")


if __name__ == "__main__":
    main()
