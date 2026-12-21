package com.example.blog.web;

import com.example.blog.constants.PaginationConstants;
import com.example.blog.po.Doc;
import com.example.blog.po.Result;
import com.example.blog.po.StatusCode;
import com.example.blog.service.DocReaderService;
import com.example.blog.service.DocService;
import com.example.blog.service.impl.DocReaderServiceImpl.DocReaderException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.web.PageableDefault;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

@RestController
public class DocShowController {

    private final DocService docService;
    private final DocReaderService docReaderService;

    public DocShowController(DocService docService, DocReaderService docReaderService) {
        this.docService = docService;
        this.docReaderService = docReaderService;
    }

    static String resolveRelativePath(Doc doc) {
        String namespace = doc.getDocNamespace() == null || doc.getDocNamespace().isBlank()
                ? "blog/docs"
                : doc.getDocNamespace().trim();
        namespace = namespace.replaceAll("^/+|/+$", "");
        String filename = doc.getFilename() == null ? "" : doc.getFilename().trim();
        int lastSlash = filename.lastIndexOf('/');
        String actualFilename = lastSlash >= 0 ? filename.substring(lastSlash + 1) : filename;
        return namespace + "/" + actualFilename;
    }

    private static String normalizeType(Doc doc) {
        String raw = doc.getFileType() == null ? "" : doc.getFileType().trim().toLowerCase(Locale.ROOT);
        if (raw.startsWith(".")) raw = raw.substring(1);
        if (raw.isEmpty()) {
            String name = doc.getFilename() == null ? "" : doc.getFilename();
            int dot = name.lastIndexOf('.');
            raw = dot >= 0 ? name.substring(dot + 1).toLowerCase(Locale.ROOT) : "";
        }
        if ("htm".equals(raw)) return "html";
        return raw;
    }

    private static String filenameForDownload(Doc doc) {
        String filename = doc.getFilename() == null ? "document" : doc.getFilename();
        int lastSlash = filename.lastIndexOf('/');
        String name = lastSlash >= 0 ? filename.substring(lastSlash + 1) : filename;
        return name.isBlank() ? "document" : name;
    }

    /**
     * 让单页 HTML 文档更快出字：
     * - 外链样式表改为非阻塞加载（Google Fonts / jsDelivr / cdnjs 在国内可能很慢）；
     * - Tailwind Play CDN 脚本改为 defer，并先注入 window.tailwind.config 占位，
     *   保证后面紧跟的 `tailwind.config = {...}` 内联配置不因 defer 报错。
     */
    static String optimizeRawHtml(String html) {
        String out = html;
        java.util.regex.Pattern linkPattern = java.util.regex.Pattern.compile(
                "(?is)<link\\b([^>]*\\brel=[\"']stylesheet[\"'][^>]*)>");
        java.util.regex.Matcher linkMatcher = linkPattern.matcher(out);
        StringBuffer linkSb = new StringBuffer();
        while (linkMatcher.find()) {
            String attrs = linkMatcher.group(1);
            String tag;
            if (attrs.toLowerCase(Locale.ROOT).contains("media=")
                    || attrs.toLowerCase(Locale.ROOT).contains("onload=")) {
                tag = linkMatcher.group(0);
            } else {
                tag = "<link" + attrs + " media=\"print\" onload=\"this.media='all'\">";
            }
            linkMatcher.appendReplacement(linkSb, java.util.regex.Matcher.quoteReplacement(tag));
        }
        linkMatcher.appendTail(linkSb);
        out = linkSb.toString();

        java.util.regex.Pattern tailwindPattern = java.util.regex.Pattern.compile(
                "(?is)<script\\b([^>]*\\bsrc=[\"'][^\"']*cdn\\.tailwindcss\\.com[^\"']*[\"'][^>]*)>");
        java.util.regex.Matcher twMatcher = tailwindPattern.matcher(out);
        StringBuffer twSb = new StringBuffer();
        while (twMatcher.find()) {
            String tag = twMatcher.group(0);
            if (tag.toLowerCase(Locale.ROOT).contains("defer")) {
                twMatcher.appendReplacement(twSb, java.util.regex.Matcher.quoteReplacement(tag));
            } else {
                String deferred = tag.substring(0, tag.length() - 1) + " defer>";
                String replacement = "<script>window.tailwind=window.tailwind||{config:{}};</script>"
                        + deferred;
                twMatcher.appendReplacement(twSb, java.util.regex.Matcher.quoteReplacement(replacement));
            }
        }
        twMatcher.appendTail(twSb);
        return twSb.toString();
    }

    /**
     * 文库统一阅读接口：服务端把 docx/md/html 转成清洗后的 HTML，pdf 仅返回类型与版本。
     * 三端共用同一份渲染结果，不再各自解析原始文件。
     */
    @GetMapping("/docs/{docId}/render")
    public ResponseEntity<Result<Map<String, Object>>> renderDoc(@PathVariable String docId) {
        try {
            Doc doc = docService.getDocByDocId(docId);
            DocReaderService.RenderedDoc rendered = docReaderService.render(resolveRelativePath(doc));
            Map<String, Object> data = new LinkedHashMap<>();
            data.put("docId", doc.getDocId());
            data.put("title", doc.getTitle());
            data.put("type", rendered.type());
            data.put("html", rendered.html());
            data.put("version", rendered.version());
            return ResponseEntity.ok(new Result<>(true, StatusCode.OK, "获取阅读内容成功", data));
        } catch (DocReaderException e) {
            return ResponseEntity.status(e.getStatus())
                    .body(new Result<>(false, StatusCode.ERROR, e.getMessage(), null));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND)
                    .body(new Result<>(false, StatusCode.ERROR, "文档不存在或无法访问", null));
        }
    }

    /**
     * 文档原文件流：PDF 默认 inline（供 Web/App 内嵌阅读，支持 Range），其余类型强制附件；
     * 传 download=1 时所有类型都作为附件下载。
     */
    @GetMapping("/docs/{docId}/file")
    public ResponseEntity<byte[]> docFile(
            @PathVariable String docId,
            @RequestParam(value = "download", required = false) String download,
            @RequestHeader(value = "Range", required = false) String rangeHeader) {
        try {
            Doc doc = docService.getDocByDocId(docId);
            String type = normalizeType(doc);
            DocReaderService.FileStream stream =
                    docReaderService.fetchFile(resolveRelativePath(doc), rangeHeader);

            boolean forceDownload = "1".equals(download) || "true".equalsIgnoreCase(download);
            boolean inline = "pdf".equals(type) && !forceDownload;

            HttpHeaders headers = new HttpHeaders();
            MediaType mediaType = inline ? MediaType.APPLICATION_PDF
                    : ("html".equals(type) ? MediaType.TEXT_HTML : MediaType.APPLICATION_OCTET_STREAM);
            headers.setContentType(mediaType);
            if (stream.acceptRanges() != null) {
                headers.set(HttpHeaders.ACCEPT_RANGES, stream.acceptRanges());
            } else if (inline) {
                headers.set(HttpHeaders.ACCEPT_RANGES, "bytes");
            }
            if (stream.contentRange() != null) {
                headers.set(HttpHeaders.CONTENT_RANGE, stream.contentRange());
            }
            if (stream.etag() != null) {
                headers.setETag(stream.etag());
            }
            if (stream.lastModified() != null) {
                headers.set(HttpHeaders.LAST_MODIFIED, stream.lastModified());
            }
            ContentDisposition disposition = (inline ? ContentDisposition.inline() : ContentDisposition.attachment())
                    .filename(filenameForDownload(doc), StandardCharsets.UTF_8)
                    .build();
            headers.setContentDisposition(disposition);
            headers.setCacheControl("public, max-age=300");

            return ResponseEntity.status(stream.status()).headers(headers).body(stream.body());
        } catch (DocReaderException e) {
            return ResponseEntity.status(e.getStatus()).body(null);
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(null);
        }
    }

    /**
     * 原始 HTML 文库文档：仅用于 Web 端 sandboxed iframe 展示完整交互页面。
     * 响应带 CSP sandbox（不给 allow-same-origin），即使用户打开原始 HTML 也无法在本站源下执行脚本。
     */
    @GetMapping("/docs/{docId}/html")
    public ResponseEntity<String> docRawHtml(@PathVariable String docId) {
        try {
            Doc doc = docService.getDocByDocId(docId);
            if (!"html".equals(normalizeType(doc))) {
                return ResponseEntity.status(HttpStatus.UNSUPPORTED_MEDIA_TYPE).body("Not an HTML document");
            }
            String relativePath = resolveRelativePath(doc);
            DocReaderService.FileStream stream = docReaderService.fetchFile(relativePath, null);
            String html = new String(stream.body(), StandardCharsets.UTF_8);

            String dir = relativePath.contains("/")
                    ? relativePath.substring(0, relativePath.lastIndexOf('/') + 1)
                    : "";
            String baseHref = docReaderService.publicFileBaseUrl() + "/" + dir;
            String baseTag = "<base href=\"" + baseHref.replace("\"", "&quot;") + "\">";
            java.util.regex.Matcher head = java.util.regex.Pattern
                    .compile("(?i)<head[^>]*>")
                    .matcher(html);
            if (head.find()) {
                html = html.substring(0, head.end()) + baseTag + html.substring(head.end());
            } else {
                html = baseTag + html;
            }
            html = optimizeRawHtml(html);

            HttpHeaders headers = new HttpHeaders();
            headers.setContentType(new MediaType("text", "html", StandardCharsets.UTF_8));
            headers.set("Content-Security-Policy",
                    "sandbox allow-scripts allow-popups allow-popups-to-escape-sandbox");
            headers.setCacheControl("public, max-age=300");
            return ResponseEntity.ok().headers(headers).body(html);
        } catch (DocReaderException e) {
            return ResponseEntity.status(e.getStatus()).body(null);
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(null);
        }
    }

    @GetMapping("/docs")
    public Result<?> listDocs(
            @RequestParam(required = false) Integer page,
            @RequestParam(required = false) Integer size,
            @PageableDefault(size = PaginationConstants.DEFAULT_PAGE_SIZE, sort = {"createTime"}, direction = Sort.Direction.DESC) Pageable pageable) {
        if (page != null && size != null) {
            Sort sort = Sort.by(Sort.Direction.DESC, "createTime");
            Pageable customPageable = PageRequest.of(page - 1, size, sort);
            return new Result<>(true, StatusCode.OK, "获取文件列表成功", docService.listPublishedDoc(customPageable));
        }
        return new Result<>(true, StatusCode.OK, "获取文件列表成功", docService.listPublishedDoc());
    }

    @GetMapping("/docs/hot")
    public Result<Page<Doc>> hotDocs(
            @RequestParam(defaultValue = "10") Integer size,
            @RequestParam(defaultValue = "1") Integer page) {
        Pageable pageable = PageRequest.of(page - 1, size, Sort.by(Sort.Direction.DESC, "viewCount"));
        return new Result<>(true, StatusCode.OK, "获取热门文件成功", docService.listHotDoc(pageable));
    }

    @GetMapping("/docs/recommended")
    public Result<List<Doc>> recommendedDocs(
            @RequestParam(defaultValue = "10") Integer size) {
        return new Result<>(true, StatusCode.OK, "获取推荐文件成功", docService.listRecommendDocTop(size));
    }

    @GetMapping("/docs/{docId}")
    public Result<Doc> getDocByDocId(@PathVariable String docId) {
        return new Result<>(true, StatusCode.OK, "获取文件成功", docService.getDocByDocId(docId));
    }

    @PostMapping("/docs/{docId}/view")
    public Result<Void> incrementViewCount(@PathVariable String docId) {
        if (docService.incrementViewCount(docId)) {
            return new Result<>(true, StatusCode.OK, "更新访问量成功");
        }
        return new Result<>(false, StatusCode.ERROR, "更新访问量失败");
    }
}
