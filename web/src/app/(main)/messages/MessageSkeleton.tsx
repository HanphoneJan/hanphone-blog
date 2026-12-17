import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

interface MessageRowSkeletonProps {
  level?: number
  isMobile?: boolean
  isAdmin?: boolean
  showBadge?: boolean
  withReply?: boolean
}

function MessageRowSkeleton({
  level = 0,
  isMobile = false,
  isAdmin = false,
  showBadge = false,
  withReply = false
}: MessageRowSkeletonProps) {
  const isRootMessage = level === 0

  return (
    <li
      className={
        isRootMessage ? 'msg-root scroll-mt-24' : 'msg-reply msg-reply-indent'
      }
    >
      <div className="flex gap-3">
        <div
          className={`msg-avatar shrink-0 ${
            isRootMessage ? 'w-10 h-10' : 'w-8 h-8'
          }`}
        >
          <SkeletonBlock className="msg-skeleton h-full w-full" />
        </div>

        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-2 flex-wrap">
            <SkeletonBlock
              className={`msg-skeleton ${
                isRootMessage ? 'h-4 w-20' : 'h-3.5 w-16'
              }`}
            />
            {showBadge && <SkeletonBlock className="msg-skeleton h-4 w-10" />}
          </div>

          <div className="msg-content mt-1">
            <SkeletonBlock className="msg-skeleton h-4 w-full" />
            <SkeletonBlock className="msg-skeleton mt-2 h-4 w-2/3" />
          </div>

          <div className="flex items-center gap-2 mt-2">
            <SkeletonBlock
              className={`msg-skeleton ${
                isRootMessage ? 'h-3 w-14' : 'h-3 w-12'
              }`}
            />
            {!isMobile && (
              <SkeletonBlock className="msg-skeleton h-3.5 w-9" />
            )}
            {isAdmin && (
              <SkeletonBlock className="msg-skeleton h-3.5 w-12" />
            )}
          </div>

          {withReply && (
            <div className="mt-0">
              <div className="msg-expand-btn pointer-events-none">
                <SkeletonBlock className="msg-skeleton h-3 w-14" />
              </div>
              <ul className="mt-0 space-y-1">
                <MessageRowSkeleton
                  level={level + 1}
                  isMobile={isMobile}
                  isAdmin={isAdmin}
                />
              </ul>
            </div>
          )}
        </div>
      </div>
    </li>
  )
}

interface MessagesSkeletonProps {
  isMobile?: boolean
  isAdmin?: boolean
}

/** 留言列表骨架：与 MessageClient 的根留言 / 子回复布局一致 */
export function MessagesSkeleton({
  isMobile = false,
  isAdmin = false
}: MessagesSkeletonProps) {
  return (
    <SkeletonGroup label="正在加载留言">
      <ul>
        <MessageRowSkeleton
          isMobile={isMobile}
          isAdmin={isAdmin}
          showBadge
          withReply
        />
        <MessageRowSkeleton isMobile={isMobile} isAdmin={isAdmin} />
      </ul>
    </SkeletonGroup>
  )
}
