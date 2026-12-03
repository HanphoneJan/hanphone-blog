ARG GO_JUDGE_IMAGE=criyle/go-judge:latest

# go-judge 官方镜像只带沙箱本身；判题需要的 Python 运行时由第二层提供。
# 只拷二进制，不继承它的发行版：判题解释器必须是 3.9，与文档站一致。
FROM ${GO_JUDGE_IMAGE} AS gojudge

FROM python:3.9-slim

COPY --from=gojudge /opt/go-judge /opt/go-judge

# ML23（k-Means）需要 numpy；2.0.2 是最后支持 Python 3.9 的 2.x。
RUN pip install --no-cache-dir numpy==2.0.2

# compose 的 command 会接在 entrypoint 后面（-http-addr 等参数）。
ENTRYPOINT ["/opt/go-judge"]
