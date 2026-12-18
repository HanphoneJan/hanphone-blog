import BlogAdminTabs from './components/BlogAdminTabs'

export default function AdminBlogsLayout({
  children
}: {
  children: React.ReactNode
}) {
  return (
    <>
      <BlogAdminTabs />
      {children}
    </>
  )
}
