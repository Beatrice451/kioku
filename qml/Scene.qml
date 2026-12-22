import QtQuick

Canvas {
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const c = getContext("2d");
        c.reset();
        c.scale(width / 600, height / 240);
        c.beginPath();
        c.roundedRect(0, 0, 600, 240, 26, 26);
        c.clip();
        function poly(points, color) {
            c.fillStyle = color;
            c.beginPath();
            c.moveTo(points[0], points[1]);
            for (let i = 2; i < points.length; i += 2)
                c.lineTo(points[i], points[i + 1]);
            c.closePath();
            c.fill();
        }
        function circle(x, y, r, color) {
            c.fillStyle = color;
            c.beginPath();
            c.arc(x, y, r, 0, Math.PI * 2);
            c.fill();
        }
        let g = c.createLinearGradient(0, 0, 0, 200);
        g.addColorStop(0, "#423e69");
        g.addColorStop(.52, "#9785b5");
        g.addColorStop(.84, "#efafae");
        g.addColorStop(1, "#675885");
        c.fillStyle = g;
        c.fillRect(0, 0, 600, 240);
        for (let i = 1; i < 63; i++)
            circle((i * 157) % 596, (i * i * 47) % 115, i % 3 ? .65 : 1.1, "#ddd3ef");
        circle(472, 104, 68, "rgba(255,198,186,0.12)");
        circle(472, 104, 57, "rgba(255,210,169,0.18)");
        circle(472, 104, 48, "#ffdbc4");
        for (let i = 0; i < 11; i++) {
            let x = 225 + i * 37, y = 99 + i * 41 % 70;
            poly([x, y, x + 45, y - 2, x + 58, y - 5, x + 73, y - 4, x + 81, y - 2, x + 120, y], "rgba(255,215,209,.42)");
        }
        for (let i = 0; i < 3; i++) {
            let x = 375 + i * 17, y = [52, 44, 49][i];
            poly([x - 6, y - 2, x, y, x + 5, y - 3, x, y + 2], "#393455");
        }
        poly([185, 187, 309, 148, 358, 128, 397, 107, 423, 88, 439, 88, 462, 105, 481, 118, 529, 143, 600, 159, 600, 240, 180, 240], "#625580");
        poly([265, 186, 362, 128, 422, 89, 430, 89, 414, 109, 394, 125, 400, 124, 358, 156, 395, 135, 367, 164], "#8875a3");
        poly([363, 126, 395, 106, 423, 88, 439, 88, 461, 104, 488, 122, 460, 111, 468, 119, 448, 107, 443, 111, 432, 98, 427, 109, 421, 105, 400, 123, 408, 109, 389, 122, 394, 115], "#f1d5dc");
        function ridge(y, amp, phase, color) {
            let p = [0, 245];
            for (let x = 0; x <= 604; x += 2)
                p.push(x, y + amp * Math.sin(x / 68 + phase) + 4 * Math.cos(x / 18) + Math.sin(x * 33) * 1.5);
            p.push(604, 245);
            poly(p, color);
        }
        ridge(161, 13, 1, "#514873");
        ridge(175, 18, 2, "#403a61");
        function pine(x, y, h, col) {
            for (let j = 0; j < 6; j++) {
                let w = h * (.05 + j * .023), a = y - h + j * h * .123;
                poly([x, a, x - w, a + h * .28, x, a + h * .24, x + w, a + h * .28], col);
            }
        }
        for (let i = 0; i < 150; i++)
            pine(i * 4, 192 + 17 * Math.sin(i / 17 + 2), 12 + i * 37 % 18, "#403a61");
        ridge(193, 21, 1.5, "#302d50");
        ridge(220, 24, 2.7, "#24223c");
        for (let i = 0; i < 50; i++)
            pine(600 - i * 4, 226 - i * .14, 18 + (i * 23 % 69) * (1 - i / 50), "#24223c");
        let wash = c.createLinearGradient(0, 0, 450, 0);
        wash.addColorStop(0, "#2b2746");
        wash.addColorStop(.38, "rgba(43,39,70,.95)");
        wash.addColorStop(1, "rgba(43,39,70,0)");
        c.fillStyle = wash;
        c.fillRect(0, 0, 600, 240);
    }
}
