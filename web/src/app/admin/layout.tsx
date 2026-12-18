// layout.tsx
import AdminHeader from '@/components/AdminHeader'
import AdminGuard from '@/components/AdminGuard'
import SkeletonPreviewToggle from '@/components/shared/SkeletonPreviewToggle'

export default function AdminLayout({
  children
}: Readonly<{
  children: React.ReactNode
}>) {
  return (
    <div>
      <AdminGuard>
        <AdminHeader>{children}</AdminHeader>
      </AdminGuard>
      {process.env.NODE_ENV !== 'production' && <SkeletonPreviewToggle />}
    </div>
  )
}
