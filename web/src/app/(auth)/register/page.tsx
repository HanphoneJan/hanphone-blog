'use client'

import { Suspense } from 'react'
import { useSearchParams } from 'next/navigation'
import RegisterForm from '@/components/RegisterForm'

function RegisterFormWithParams() {
  const searchParams = useSearchParams()
  const next = searchParams.get('next')
  return <RegisterForm mode="page" redirectTo={next ?? undefined} />
}

export default function RegisterPage() {
  return (
    <Suspense fallback={<div className="min-h-screen bg-[rgb(var(--bg))]" />}>
      <RegisterFormWithParams />
    </Suspense>
  )
}
