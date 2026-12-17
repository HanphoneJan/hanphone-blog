// CSS Modules（Next.js 默认导出类名映射对象）。
// 注意这里不能声明成 `string`：通配 `*.css` 会先命中 `*.module.css`，
// 那样 `styles.xxx` 会被当成字符串属性访问而报错。
declare module '*.css' {
  const classes: { readonly [key: string]: string }
  export default classes
}
