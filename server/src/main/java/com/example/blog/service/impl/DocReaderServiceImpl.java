package com.example.blog.service.impl;

import com.example.blog.service.DocReaderService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.web.client.RestTemplateBuilder;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Service;
import org.springframework.web.client.HttpStatusCodeException;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.util.UriComponentsBuilder;

import java.net.URI;
import java.time.Duration;
import java.util.List;

@Service
public class DocReaderServiceImpl implements DocReaderService {

    private static final Logger logger = LoggerFactory.getLogger(DocReaderServiceImpl.class);
    private static final String RENDER_ENDPOINT = "/internal/docs/render";

    private final RestTemplate restTemplate;
    private final ObjectMapper objectMapper;

    @Value("${file.service.base-url:https://hanphone.top}")
    private String fileServiceBaseUrl;

    @Value("${file.service.internal-url:http://127.0.0.1:4000}")
    private String fileServiceInternalUrl;

    @Value("${internal.api.key:}")
    private String internalApiKey;

    public DocReaderServiceImpl(RestTemplateBuilder restTemplateBuilder, ObjectMapper objectMapper) {
        this.restTemplate = restTemplateBuilder
                .setConnectTimeout(Duration.ofSeconds(10))
                .setReadTimeout(Duration.ofSeconds(45))
                .build();
        this.objectMapper = objectMapper;
    }

    @Override
    public RenderedDoc render(String relativePath) {
        if (internalApiKey == null || internalApiKey.isBlank()) {
            throw new DocReaderException(503, "未配置内部服务密钥，无法渲染文档");
        }
        try {
            URI uri = UriComponentsBuilder.fromUriString(internalBaseUrl())
                    .path(RENDER_ENDPOINT)
                    .queryParam("path", relativePath)
                    .build()
                    .encode()
                    .toUri();
            HttpHeaders headers = new HttpHeaders();
            headers.set("x-internal-key", internalApiKey);
            headers.setAccept(List.of(MediaType.APPLICATION_JSON));

            ResponseEntity<String> response = restTemplate.exchange(
                    uri, HttpMethod.GET, new HttpEntity<>(headers), String.class);
            JsonNode root = objectMapper.readTree(response.getBody() == null ? "{}" : response.getBody());
            String type = root.path("type").asText("");
            String html = root.path("html").asText("");
            String version = root.path("version").asText("");
            return new RenderedDoc(type, html, version);
        } catch (HttpStatusCodeException e) {
            int status = e.getStatusCode().value();
            logger.warn("文档渲染失败({}): {}", status, relativePath);
            if (status == 404) {
                throw new DocReaderException(404, "文档源文件不存在");
            }
            if (status == 415 || status == 422) {
                throw new DocReaderException(422, "文档解析失败");
            }
            throw new DocReaderException(502, "文档渲染服务异常");
        } catch (DocReaderException e) {
            throw e;
        } catch (Exception e) {
            logger.warn("文档渲染异常: {}", relativePath, e);
            throw new DocReaderException(502, "文档渲染服务异常");
        }
    }

    @Override
    public FileStream fetchFile(String relativePath, String rangeHeader) {
        try {
            URI uri = UriComponentsBuilder.fromUriString(internalBaseUrl())
                    .path("/")
                    .pathSegment(relativePath.split("/"))
                    .build()
                    .encode()
                    .toUri();
            HttpHeaders requestHeaders = new HttpHeaders();
            if (rangeHeader != null && !rangeHeader.isBlank()) {
                requestHeaders.set(HttpHeaders.RANGE, rangeHeader);
            }
            ResponseEntity<byte[]> response = restTemplate.exchange(
                    uri, HttpMethod.GET, new HttpEntity<>(requestHeaders), byte[].class);
            HttpHeaders h = response.getHeaders();
            byte[] body = response.getBody() == null ? new byte[0] : response.getBody();
            String contentLength = h.getFirst(HttpHeaders.CONTENT_LENGTH);
            if (contentLength == null) {
                contentLength = String.valueOf(body.length);
            }
            return new FileStream(
                    body,
                    response.getStatusCode().value(),
                    h.getContentType() == null ? MediaType.APPLICATION_OCTET_STREAM_VALUE : h.getContentType().toString(),
                    h.getFirst(HttpHeaders.CONTENT_RANGE),
                    h.getFirst(HttpHeaders.ACCEPT_RANGES),
                    contentLength,
                    h.getETag(),
                    h.getFirst(HttpHeaders.LAST_MODIFIED)
            );
        } catch (HttpStatusCodeException e) {
            int status = e.getStatusCode().value();
            if (status == 404) {
                throw new DocReaderException(404, "文档源文件不存在");
            }
            logger.warn("读取文档文件失败({}): {}", status, relativePath);
            throw new DocReaderException(502, "文件服务异常");
        } catch (Exception e) {
            logger.warn("读取文档文件异常: {}", relativePath, e);
            throw new DocReaderException(502, "文件服务异常");
        }
    }

    @Override
    public String publicFileBaseUrl() {
        return baseUrl();
    }

    private String baseUrl() {
        String base = fileServiceBaseUrl == null || fileServiceBaseUrl.isBlank()
                ? "https://hanphone.top"
                : fileServiceBaseUrl.trim();
        return base.replaceAll("/+$", "");
    }

    /** 内部调用 admin-file 优先走本机端口；未配置时回退到对外地址。 */
    private String internalBaseUrl() {
        String internal = fileServiceInternalUrl == null || fileServiceInternalUrl.isBlank()
                ? null
                : fileServiceInternalUrl.trim();
        if (internal != null) {
            return internal.replaceAll("/+$", "");
        }
        return baseUrl();
    }

    /** 文库阅读服务异常，携带 HTTP 状态码供控制器映射。 */
    public static class DocReaderException extends RuntimeException {
        private final int status;

        public DocReaderException(int status, String message) {
            super(message);
            this.status = status;
        }

        public int getStatus() {
            return status;
        }
    }
}
