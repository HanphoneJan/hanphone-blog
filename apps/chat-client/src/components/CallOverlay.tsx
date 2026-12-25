import React, { useEffect, useRef, useState } from 'react';
import {
  Mic,
  MicOff,
  Phone,
  PhoneOff,
  Video,
  VideoOff,
  Loader2,
  User,
} from 'lucide-react';
import { Avatar, AvatarFallback, AvatarImage } from '@/components/ui/avatar';
import { Button } from '@/components/ui/button';
import { useCall } from '../contexts/CallContext';

function formatDuration(startedAt: number | null): string {
  if (!startedAt) return '00:00';
  const total = Math.max(0, Math.floor((Date.now() - startedAt) / 1000));
  const mm = Math.floor(total / 60).toString().padStart(2, '0');
  const ss = (total % 60).toString().padStart(2, '0');
  return `${mm}:${ss}`;
}

const CallOverlay: React.FC = () => {
  const { call, acceptCall, rejectCall, cancelCall, hangup, toggleMute, toggleCamera } = useCall();
  const remoteVideoRef = useRef<HTMLVideoElement>(null);
  const localVideoRef = useRef<HTMLVideoElement>(null);
  const [tick, setTick] = useState(0);

  useEffect(() => {
    if (call.status !== 'active' || !call.startedAt) return;
    const timer = window.setInterval(() => setTick((value) => value + 1), 1000);
    return () => window.clearInterval(timer);
  }, [call.status, call.startedAt]);

  useEffect(() => {
    const el = remoteVideoRef.current;
    if (el && el.srcObject !== call.remoteStream) {
      el.srcObject = call.remoteStream;
      if (call.remoteStream) {
        void el.play().catch(() => undefined);
      }
    }
  }, [call.remoteStream, call.status]);

  useEffect(() => {
    const el = localVideoRef.current;
    if (el && el.srcObject !== call.localStream) {
      el.srcObject = call.localStream;
      if (call.localStream) {
        void el.play().catch(() => undefined);
      }
    }
  }, [call.localStream, call.status]);

  if (call.status === 'idle' || !call.peer) return null;

  const isVideo = call.media === 'video';
  const peer = call.peer;
  const mediaLabel = isVideo ? '视频通话' : '语音通话';

  const avatar = (
    <Avatar className="h-20 w-20 ring-2 ring-white/15">
      <AvatarImage src={peer.avatar} />
      <AvatarFallback className="bg-white/10 text-white">
        <User className="h-9 w-9" />
      </AvatarFallback>
    </Avatar>
  );

  if (call.status === 'incoming') {
    return (
      <div className="fixed inset-0 z-[80] flex items-center justify-center bg-black/70 backdrop-blur-md px-4">
        <div className="w-full max-w-[340px] rounded-[28px] border border-white/10 bg-[#171718] p-6 text-white shadow-2xl">
          <div className="flex flex-col items-center gap-3 text-center">
            <p className="text-xs tracking-widest text-white/50">来电 · {mediaLabel}</p>
            {avatar}
            <div>
              <h3 className="text-lg font-semibold">{peer.nickname}</h3>
              <p className="mt-1 text-xs text-white/55">邀请你进行{mediaLabel}</p>
            </div>
          </div>
          <div className="mt-7 flex items-center justify-center gap-10">
            <button
              type="button"
              onClick={rejectCall}
              className="flex h-14 w-14 items-center justify-center rounded-full bg-red-500 text-white transition hover:bg-red-600"
              title="拒接"
              aria-label="拒接"
            >
              <PhoneOff className="h-6 w-6" />
            </button>
            <button
              type="button"
              onClick={() => void acceptCall()}
              className="flex h-14 w-14 items-center justify-center rounded-full bg-green-500 text-white transition hover:bg-green-600"
              title="接听"
              aria-label="接听"
            >
              {isVideo ? <Video className="h-6 w-6" /> : <Phone className="h-6 w-6" />}
            </button>
          </div>
        </div>
      </div>
    );
  }

  if (call.status === 'outgoing' || call.status === 'connecting') {
    return (
      <div className="fixed inset-0 z-[80] flex items-center justify-center bg-black/70 backdrop-blur-md px-4">
        <div className="w-full max-w-[340px] rounded-[28px] border border-white/10 bg-[#171718] p-6 text-white shadow-2xl">
          <div className="flex flex-col items-center gap-3 text-center">
            <p className="text-xs tracking-widest text-white/50">
              {call.status === 'outgoing' ? `正在呼叫 · ${mediaLabel}` : '正在连接...'}
            </p>
            {avatar}
            <div>
              <h3 className="text-lg font-semibold">{peer.nickname}</h3>
              <p className="mt-1 text-xs text-white/55">
                {call.status === 'outgoing' ? '等待对方接听' : '正在建立加密连接'}
              </p>
            </div>
            {call.status === 'connecting' && (
              <Loader2 className="h-5 w-5 animate-spin text-white/50" />
            )}
          </div>
          <div className="mt-7 flex justify-center">
            <button
              type="button"
              onClick={call.status === 'outgoing' ? cancelCall : hangup}
              className="flex h-14 w-14 items-center justify-center rounded-full bg-red-500 text-white transition hover:bg-red-600"
              title="取消"
              aria-label="取消"
            >
              <PhoneOff className="h-6 w-6" />
            </button>
          </div>
        </div>
      </div>
    );
  }

  // active
  return (
    <div className="fixed inset-0 z-[80] flex flex-col bg-[#0b0b0c] text-white">
      <div className="relative flex-1 overflow-hidden">
        <video
          ref={remoteVideoRef}
          autoPlay
          playsInline
          className={isVideo ? 'h-full w-full object-cover' : 'pointer-events-none absolute h-px w-px opacity-0'}
        />
        {isVideo && !call.remoteStream && (
          <div className="absolute inset-0 flex flex-col items-center justify-center gap-3 bg-[#0b0b0c]">
            {avatar}
            <p className="text-sm text-white/60">等待对方画面...</p>
          </div>
        )}
        {!isVideo && (
          <div className="flex h-full flex-col items-center justify-center gap-4 bg-gradient-to-b from-[#171718] to-[#0b0b0c]">
            {avatar}
            <div className="text-center">
              <h3 className="text-lg font-semibold">{peer.nickname}</h3>
              <p className="mt-1 text-sm tabular-nums text-white/55">
                {formatDuration(call.startedAt)}
              </p>
            </div>
          </div>
        )}

        {isVideo && call.localStream && (
          <div className="absolute right-4 top-4 h-36 w-24 overflow-hidden rounded-2xl border border-white/15 bg-black shadow-lg sm:h-44 sm:w-32">
            <video
              ref={localVideoRef}
              autoPlay
              playsInline
              muted
              className={`h-full w-full -scale-x-100 object-cover ${call.cameraOff ? 'opacity-0' : ''}`}
            />
            {call.cameraOff && (
              <div className="absolute inset-0 flex items-center justify-center bg-black/70">
                <VideoOff className="h-5 w-5 text-white/60" />
              </div>
            )}
          </div>
        )}

        <div className="pointer-events-none absolute left-0 right-0 top-0 flex items-center justify-center gap-2 bg-gradient-to-b from-black/55 to-transparent px-4 py-4">
          <span className="text-sm font-medium">{peer.nickname}</span>
          <span className="text-xs tabular-nums text-white/60">
            {formatDuration(call.startedAt)}
          </span>
        </div>
      </div>

      <div className="flex items-center justify-center gap-5 px-4 pb-[max(1.5rem,env(safe-area-inset-bottom))] pt-5">
        <Button
          type="button"
          variant="ghost"
          size="icon"
          onClick={toggleMute}
          className={`h-12 w-12 rounded-full ${call.muted ? 'bg-white/10 text-white hover:bg-white/20' : 'bg-white text-black hover:bg-white/90'}`}
          title={call.muted ? '取消静音' : '静音'}
          aria-label={call.muted ? '取消静音' : '静音'}
        >
          {call.muted ? <MicOff className="h-5 w-5" /> : <Mic className="h-5 w-5" />}
        </Button>
        {isVideo && (
          <Button
            type="button"
            variant="ghost"
            size="icon"
            onClick={toggleCamera}
            className={`h-12 w-12 rounded-full ${call.cameraOff ? 'bg-white/10 text-white hover:bg-white/20' : 'bg-white text-black hover:bg-white/90'}`}
            title={call.cameraOff ? '打开摄像头' : '关闭摄像头'}
            aria-label={call.cameraOff ? '打开摄像头' : '关闭摄像头'}
          >
            {call.cameraOff ? <VideoOff className="h-5 w-5" /> : <Video className="h-5 w-5" />}
          </Button>
        )}
        <Button
          type="button"
          variant="ghost"
          size="icon"
          onClick={hangup}
          className="h-14 w-14 rounded-full bg-red-500 text-white hover:bg-red-600"
          title="挂断"
          aria-label="挂断"
        >
          <PhoneOff className="h-6 w-6" />
        </Button>
      </div>
      <span className="sr-only">{tick}</span>
    </div>
  );
};

export default CallOverlay;
