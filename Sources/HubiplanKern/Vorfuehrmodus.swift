import Foundation

/// Vorführmodus (erfundener Demoverein, kein Server) nur über das Startargument `-demo 1`,
/// nicht über gespeicherte Einstellungen (Prüfung 13.12., Nr. 20). Die App lässt ihn
/// außerdem nur in Testbauten und im Simulator zu.
public enum Vorfuehrmodus {
    public static func verlangt(_ argumente: [String]) -> Bool {
        guard let stelle = argumente.firstIndex(of: "-demo"), stelle + 1 < argumente.count else { return false }
        return ["1", "YES", "true"].contains(argumente[stelle + 1])
    }
}
