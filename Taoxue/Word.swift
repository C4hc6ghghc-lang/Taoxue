import Foundation

// Store page images in an uncompressed OOXML ZIP. This keeps mixed ink and text aligned.
final class WordWriter {
    private let handle: FileHandle
    private var directory = Data()
    private var count: UInt16 = 0
    private var body = "", links = ""
    init(_ url: URL) throws {
        try Data().write(to: url)
        handle = try FileHandle(forWritingTo: url)
    }
    private func entry(_ name: String, _ data: Data) throws {
        let offset = try handle.offset()
        guard offset < UInt32.max, data.count < UInt32.max, count < UInt16.max else { throw Failure.format }
        var checksum = CRC32()
        checksum.update(data)
        let crc = checksum.value
        let path = Data(name.utf8)
        var fields = Data()
        fields.u16(20, 0, 0, 0, 33)
        fields.u32(crc, UInt32(data.count), UInt32(data.count))
        fields.u16(UInt16(path.count), 0)
        var local = Data()
        local.u32(0x0403_4b50)
        local.append(fields)
        local.append(path)
        try handle.write(contentsOf: local)
        try handle.write(contentsOf: data)
        directory.u32(0x0201_4b50)
        directory.u16(20)
        directory.append(fields)
        directory.u16(0, 0, 0)
        directory.u32(0, UInt32(offset))
        directory.append(path)
        count += 1
    }
    func image(_ bytes: Data, size: CGSize) throws {
        let id = Int(count) + 1
        try entry("word/media/p\(id).jpg", bytes)
        let scale = min(5_300_000 / size.width, 8_200_000 / size.height)
        let dimensions = "cx=\"\(Int(size.width*scale))\" cy=\"\(Int(size.height*scale))\""
        links += """
            <Relationship Id="r\(id)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/p\(id).jpg"/>
            """
        body += """
            <w:p><w:pPr>\(id > 1 ? "<w:pageBreakBefore/>" : "")<w:jc w:val="center"/></w:pPr><w:r><w:drawing>
            <wp:inline><wp:extent \(dimensions)/><wp:docPr id="\(id)" name="Page \(id)"/>
            <a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
            <pic:pic><pic:nvPicPr><pic:cNvPr id="\(id)" name="p\(id).jpg"/><pic:cNvPicPr/></pic:nvPicPr>
            <pic:blipFill><a:blip r:embed="r\(id)"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>
            <pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext \(dimensions)/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>
            </pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>
            """
    }
    func finish() throws {
        let start = "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        try entry(
            "[Content_Types].xml",
            Data(
                """
                <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="jpg" ContentType="image/jpeg"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>
                """.utf8))
        try entry(
            "_rels/.rels",
            Data(
                """
                \(start)<Relationship Id="r1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
                """.utf8))
        try entry("word/_rels/document.xml.rels", Data((start + links + "</Relationships>").utf8))
        try entry(
            "word/document.xml",
            Data(
                """
                <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><w:body>\(body)<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720" w:header="0" w:footer="0" w:gutter="0"/></w:sectPr></w:body></w:document>
                """.utf8))
        guard let offset = UInt32(exactly: try handle.offset()) else { throw Failure.format }
        try handle.write(contentsOf: directory)
        var end = Data()
        end.u32(0x0605_4b50)
        end.u16(0, 0, count, count)
        end.u32(UInt32(directory.count), offset)
        end.u16(0)
        try handle.write(contentsOf: end)
        try handle.close()
    }
}
extension Data {
    fileprivate mutating func u16(_ values: UInt16...) {
        for var v in values {
            v = v.littleEndian
            Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
        }
    }
    fileprivate mutating func u32(_ values: UInt32...) {
        for var v in values {
            v = v.littleEndian
            Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
        }
    }
}
