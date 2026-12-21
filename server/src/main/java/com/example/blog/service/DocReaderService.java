package com.example.blog.service;

/**
 * 文库阅读服务：统一在服务端完成文本类文档（docx/md/html）的渲染，
 * 并将文件读取/PDF 代理收口到博客后端，客户端不再直连原始文件域。
 */
public interface DocReaderService {

    /** 服务端渲染结果（type 为 docx/md/html/pdf，pdf 时 html 为空） */
    record RenderedDoc(String type, String html, String version) {}

    /** 文件流响应（含 Range 透传字段） */
    record FileStream(
            byte[] body,
            int status,
            String contentType,
            String contentRange,
            String acceptRanges,
            String contentLength,
            String etag,
            String lastModified
    ) {}

    /**
     * 调用 admin-file 内部接口渲染文档。
     *
     * @param relativePath 相对上传根目录的路径，如 blog/docs/寒枫的作品集/《风》.pdf
     */
    RenderedDoc render(String relativePath);

    /**
     * 从文件服务读取原始文件字节（支持 Range 透传）。
     */
    FileStream fetchFile(String relativePath, String rangeHeader);

    /** 文件所在的公开基础地址（用于给原始 HTML 注入 &lt;base&gt;） */
    String publicFileBaseUrl();
}
