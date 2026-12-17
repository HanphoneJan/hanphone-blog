// layout.tsx
import AdminHeader from '@/components/AdminHeader'
import SkeletonPreviewToggle from '@/components/shared/SkeletonPreviewToggle'

export default function AdminLayout({
  children
}: Readonly<{
  children: React.ReactNode
}>) {
  return (
    <div>
      <AdminHeader>{children}</AdminHeader>
      {process.env.NODE_ENV !== 'production' && <SkeletonPreviewToggle />}
    </div>
  )
}
