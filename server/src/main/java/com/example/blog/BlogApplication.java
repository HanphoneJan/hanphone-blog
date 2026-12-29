package com.example.blog;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication
public class BlogApplication {

    public static void main(String[] args) {
        // 配置统一由 Spring Environment / systemd EnvironmentFile 提供，
        // 不再手写 .env 加载器（此前把值写进 System Properties，导致 @Value 与 System.getProperty 两套来源）
        SpringApplication.run(BlogApplication.class, args);
    }
}
