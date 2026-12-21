package com.example.blog.web;

import com.example.blog.po.Doc;
import com.example.blog.service.DocReaderService;
import com.example.blog.service.DocService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.nio.charset.StandardCharsets;

import static org.hamcrest.Matchers.containsString;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class DocShowControllerTest {

    private DocService docService;
    private DocReaderService docReaderService;
    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        docService = mock(DocService.class);
        docReaderService = mock(DocReaderService.class);
        mockMvc = MockMvcBuilders.standaloneSetup(new DocShowController(docService, docReaderService)).build();
    }

    private Doc doc(String docId, String namespace, String filename, String type) {
        Doc d = new Doc();
        d.setDocId(docId);
        d.setTitle("标题");
        d.setDocNamespace(namespace);
        d.setFilename(filename);
        d.setFileType(type);
        return d;
    }

    @Test
    void resolveRelativePath_joinsNamespaceAndBasename() {
        Doc d = doc("d1", "blog/docs/寒枫的作品集/", "子目录/《风》.pdf".replace("子目录/", ""), ".pdf");
        org.junit.jupiter.api.Assertions.assertEquals(
                "blog/docs/寒枫的作品集/《风》.pdf",
                DocShowController.resolveRelativePath(d));
        Doc root = doc("d2", null, "a.docx", ".docx");
        org.junit.jupiter.api.Assertions.assertEquals("blog/docs/a.docx", DocShowController.resolveRelativePath(root));
    }

    @Test
    void render_returnsSanitizedHtmlForTextDocs() throws Exception {
        when(docService.getDocByDocId("d1")).thenReturn(doc("d1", "blog/docs", "a.md", ".md"));
        when(docReaderService.render("blog/docs/a.md"))
                .thenReturn(new DocReaderService.RenderedDoc("md", "<h1>Hi</h1>", "1-2"));

        mockMvc.perform(get("/docs/d1/render"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.flag").value(true))
                .andExpect(jsonPath("$.data.type").value("md"))
                .andExpect(jsonPath("$.data.html").value("<h1>Hi</h1>"))
                .andExpect(jsonPath("$.data.version").value("1-2"));
    }

    @Test
    void file_pdfIsInlineByDefaultAndAttachmentWithDownloadParam() throws Exception {
        when(docService.getDocByDocId("p1")).thenReturn(doc("p1", "blog/docs", "《风》.pdf", ".pdf"));
        byte[] bytes = "%PDF-1.4".getBytes(StandardCharsets.UTF_8);
        when(docReaderService.fetchFile(anyString(), isNull()))
                .thenReturn(new DocReaderService.FileStream(bytes, 200, "application/pdf", null, "bytes",
                        String.valueOf(bytes.length), null, null));

        mockMvc.perform(get("/docs/p1/file"))
                .andExpect(status().isOk())
                .andExpect(header().string("Content-Type", "application/pdf"))
                .andExpect(header().string("Content-Disposition", containsString("inline")));

        mockMvc.perform(get("/docs/p1/file").param("download", "1"))
                .andExpect(status().isOk())
                .andExpect(header().string("Content-Disposition", containsString("attachment")));
    }

    @Test
    void rawHtml_isSandboxedAndInjectsBase() throws Exception {
        when(docService.getDocByDocId("h1")).thenReturn(doc("h1", "blog/docs", "guide.html", ".html"));
        byte[] bytes = "<html><head><meta charset=\"utf-8\"></head><body>ok</body></html>"
                .getBytes(StandardCharsets.UTF_8);
        when(docReaderService.fetchFile(anyString(), isNull()))
                .thenReturn(new DocReaderService.FileStream(bytes, 200, "text/html", null, null,
                        String.valueOf(bytes.length), null, null));
        when(docReaderService.publicFileBaseUrl()).thenReturn("https://hanphone.top");

        mockMvc.perform(get("/docs/h1/html"))
                .andExpect(status().isOk())
                .andExpect(header().string("Content-Security-Policy", containsString("sandbox")))
                .andExpect(header().string("Content-Security-Policy", containsString("allow-scripts")))
                .andExpect(content().string(containsString("<base href=\"https://hanphone.top/blog/docs/\">")));
    }

    @Test
    void optimizeRawHtml_makesExternalCssNonBlockingAndDefersTailwind() {
        String input = "<head><link rel=\"stylesheet\" href=\"https://fonts.googleapis.com/css2?x\">"
                + "<script src=\"https://cdn.tailwindcss.com\"></script>"
                + "<script>tailwind.config = { theme: {} }</script></head><body>ok</body>";
        String out = DocShowController.optimizeRawHtml(input);
        org.junit.jupiter.api.Assertions.assertTrue(out.contains("media=\"print\" onload=\"this.media='all'\""));
        org.junit.jupiter.api.Assertions.assertTrue(out.contains("window.tailwind=window.tailwind||{config:{}}"));
        org.junit.jupiter.api.Assertions.assertTrue(out.contains("cdn.tailwindcss.com\"></script>") || out.contains("defer>"));
        org.junit.jupiter.api.Assertions.assertTrue(out.matches("(?s).*cdn\\.tailwindcss\\.com\"[^>]*defer>.*"));
        org.junit.jupiter.api.Assertions.assertTrue(out.contains("<script>tailwind.config = { theme: {} }</script>"));
    }
}
