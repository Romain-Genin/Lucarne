import AppKit

func clamp<T: Comparable>(_ value: T, _ lower: T, _ upper: T) -> T {
    min(max(value, lower), upper)
}

/// macOS utilise deux systèmes de coordonnées :
/// - Cocoa (NSScreen, NSWindow) : origine en bas à gauche de l'écran principal, y vers le haut ;
/// - Accessibilité / Quartz (AXUIElement) : origine en haut à gauche de l'écran principal, y vers le bas.
enum ScreenMath {
    static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func toAX(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func toCocoa(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Position actuelle du pointeur, en coordonnées AX
    static var mouseAX: CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: primaryHeight - p.y)
    }

    /// Écrans triés de gauche à droite
    static var screens: [NSScreen] {
        NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
    }

    /// Écran qui contient la plus grande partie du rectangle (coordonnées AX)
    static func screen(forAX rect: CGRect) -> NSScreen? {
        let cocoa = toCocoa(rect)
        var best: NSScreen?
        var bestArea: CGFloat = -1
        for screen in NSScreen.screens {
            let inter = screen.frame.intersection(cocoa)
            let area = inter.isNull ? 0 : inter.width * inter.height
            if area > bestArea {
                best = screen
                bestArea = area
            }
        }
        return best
    }
}

struct GridCell: Equatable {
    var c: Int
    var r: Int
}

/// Sélection rectangulaire dans la grille : une case d'ancrage et une case « curseur ».
struct GridSelection: Equatable {
    var anchor: GridCell
    var cursor: GridCell

    var minC: Int { min(anchor.c, cursor.c) }
    var maxC: Int { max(anchor.c, cursor.c) }
    var minR: Int { min(anchor.r, cursor.r) }
    var maxR: Int { max(anchor.r, cursor.r) }

    /// Rectangle en fractions de la zone (x, y depuis le haut, largeur, hauteur)
    func unitRect(cols: Int, rows: Int) -> CGRect {
        CGRect(x: CGFloat(minC) / CGFloat(cols),
               y: CGFloat(minR) / CGFloat(rows),
               width: CGFloat(maxC - minC + 1) / CGFloat(cols),
               height: CGFloat(maxR - minR + 1) / CGFloat(rows))
    }
}

enum GridMath {
    /// Convertit un rectangle « unitaire » (origine en haut à gauche) en cadre Cocoa dans `area`,
    /// avec `gap` points entre les fenêtres et sur les bords.
    static func frame(unit u: CGRect, in area: CGRect, gap: CGFloat) -> CGRect {
        let a = area.insetBy(dx: gap / 2, dy: gap / 2)
        let width = u.width * a.width
        let height = u.height * a.height
        let x = a.minX + u.minX * a.width
        let y = a.maxY - u.minY * a.height - height
        let r = CGRect(x: x, y: y, width: width, height: height).insetBy(dx: gap / 2, dy: gap / 2)
        return CGRect(x: r.minX.rounded(), y: r.minY.rounded(),
                      width: r.width.rounded(), height: r.height.rounded())
    }

    /// Cases de la grille couvertes par une fenêtre (cadres Cocoa)
    static func selection(covering window: CGRect, in area: CGRect, cols: Int, rows: Int) -> GridSelection {
        let cw = area.width / CGFloat(cols)
        let ch = area.height / CGFloat(rows)
        let c0 = clamp(Int(((window.minX - area.minX) / cw + 0.2).rounded(.down)), 0, cols - 1)
        let c1 = max(c0, clamp(Int(((window.maxX - area.minX) / cw - 0.2).rounded(.up)) - 1, 0, cols - 1))
        let r0 = clamp(Int(((area.maxY - window.maxY) / ch + 0.2).rounded(.down)), 0, rows - 1)
        let r1 = max(r0, clamp(Int(((area.maxY - window.minY) / ch - 0.2).rounded(.up)) - 1, 0, rows - 1))
        return GridSelection(anchor: GridCell(c: c0, r: r0), cursor: GridCell(c: c1, r: r1))
    }
}
