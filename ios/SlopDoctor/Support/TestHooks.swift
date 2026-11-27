import Foundation

#if DEBUG
/// Launch-environment switches used by the UI tests. Debug builds only.
///
/// - `SLOPDOCTOR_SERVER`: use this server instead of the saved one.
/// - `SLOPDOCTOR_RESET=1`: forget the saved server and every token at launch.
/// - `SLOPDOCTOR_TEST_PHOTO=<path>`: photo fields offer "Use test photo", which loads that file
///   as if it had been picked, so tests never need the system photo picker.
enum TestHooks {
    static var environment: [String: String] { ProcessInfo.processInfo.environment }

    static var testPhotoURL: URL? {
        guard let path = environment["SLOPDOCTOR_TEST_PHOTO"], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path)
    }
}
#endif
