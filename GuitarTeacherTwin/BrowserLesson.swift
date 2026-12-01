import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum BrowserLesson {
    static func page(for course: TwinCourse, teacher: TwinTeacher) throws -> Data {
        try page(pack: JSONEncoder().encode(CoursePack(course: course, teacher: teacher)))
    }
    static func page(pack data: Data) throws -> Data {
        let teacher = try CoursePack.read(data).teacher
        let json = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "<", with: "\\u003c")
            .replacingOccurrences(of: ">", with: "\\u003e")
            .replacingOccurrences(of: "&", with: "\\u0026")
        func resource(_ name: String, _ ext: String) throws -> String {
            guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "BrowserPractice")
                    ?? Bundle.main.url(forResource: name, withExtension: ext) else { throw CocoaError(.fileNoSuchFile) }
            return try String(contentsOf: url, encoding: .utf8)
        }
        var html = try resource("index", "html")
        for file in ["pitch", "room"] {
            html = try html.replacingOccurrences(of: "<script src=\"\(file).js\"></script>", with: "<script>\n" + resource(file, "js") + "\n</script>")
        }
        let asset = "../Assets.xcassets/TeacherPortrait.imageset/jun-studio.jpg"
        var imageData: Data?
        if let portrait = teacher.portrait {
            #if os(macOS)
            if let image = NSImage(named: portrait)?.tiffRepresentation {
                imageData = NSBitmapImageRep(data: image)?.representation(using: .jpeg, properties: [.compressionFactor: 0.65])
            }
            #else
            imageData = UIImage(named: portrait)?.jpegData(compressionQuality: 0.65)
            #endif
        }
        if let imageData { html = html.replacingOccurrences(of: asset, with: "data:image/jpeg;base64," + imageData.base64EncodedString()) }
        else { html = html.replacingOccurrences(of: "src=\"" + asset + "\"", with: "hidden data-failed=\"1\"") }
        // Insert untrusted names and cues last. Escaping '<' prevents a JSON string from closing the script element.
        html = html.replacingOccurrences(of: "type=\"application/json\">null</script>", with: "type=\"application/json\">" + json + "</script>")
        return Data(html.utf8)
    }
}
