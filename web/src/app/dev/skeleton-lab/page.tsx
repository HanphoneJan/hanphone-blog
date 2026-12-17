import { notFound } from 'next/navigation'
import SkeletonLab from './SkeletonLab'

export default function SkeletonLabPage() {
  if (process.env.NODE_ENV === 'production') notFound()
  return <SkeletonLab />
}
