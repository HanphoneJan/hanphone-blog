import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useRef,
  useState,
  ReactNode,
} from 'react';
import { useChat } from './ChatContext';
import { useToast } from '@/components/ui/toast';
import { authService } from '../utils/authService';
import type { CallMedia, CallPeer } from '../types';

export type CallStatus = 'idle' | 'outgoing' | 'incoming' | 'connecting' | 'active';

export interface CallState {
  status: CallStatus;
  callId: string | null;
  peer: CallPeer | null;
  media: CallMedia;
  isCaller: boolean;
  localStream: MediaStream | null;
  remoteStream: MediaStream | null;
  startedAt: number | null;
  muted: boolean;
  cameraOff: boolean;
}

interface CallContextValue {
  call: CallState;
  startCall: (peer: CallPeer, media: CallMedia) => Promise<void>;
  acceptCall: () => Promise<void>;
  rejectCall: () => void;
  cancelCall: () => void;
  hangup: () => void;
  toggleMute: () => void;
  toggleCamera: () => void;
}

const INITIAL_STATE: CallState = {
  status: 'idle',
  callId: null,
  peer: null,
  media: 'audio',
  isCaller: false,
  localStream: null,
  remoteStream: null,
  startedAt: null,
  muted: false,
  cameraOff: false,
};

const FALLBACK_ICE_SERVERS: RTCIceServer[] = [
  { urls: 'stun:stun.chat.bilibili.com:3478' },
  { urls: 'stun:stun.miwifi.com:3478' },
  { urls: 'stun:stun.l.google.com:19302' },
];

const CallContext = createContext<CallContextValue | undefined>(undefined);

function mediaErrorMessage(error: unknown): string {
  if (error instanceof Error && error.message && !(error instanceof DOMException)) {
    return error.message;
  }
  const name = (error as DOMException | undefined)?.name;
  if (name === 'NotAllowedError' || name === 'PermissionDeniedError') {
    return '麦克风或摄像头权限被拒绝';
  }
  if (name === 'NotFoundError' || name === 'DevicesNotFoundError') {
    return '未找到可用的麦克风或摄像头';
  }
  if (name === 'NotReadableError' || name === 'TrackStartError') {
    return '麦克风或摄像头被其他应用占用';
  }
  return '无法打开麦克风/摄像头';
}

function playRingPulse(ctx: AudioContext) {
  try {
    if (ctx.state === 'suspended') {
      void ctx.resume().catch(() => undefined);
    }
    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(880, now);
    osc.frequency.setValueAtTime(660, now + 0.18);
    gain.gain.setValueAtTime(0.0001, now);
    gain.gain.exponentialRampToValueAtTime(0.12, now + 0.03);
    gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.45);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + 0.48);
  } catch {
    // 浏览器自动播放限制下静默失败即可，视觉来电层仍会显示
  }
}

export const CallProvider: React.FC<{ children: ReactNode }> = ({ children }) => {
  const { socket, user, token } = useChat();
  const { showToast } = useToast();
  const [call, setCall] = useState<CallState>(INITIAL_STATE);

  const statusRef = useRef<CallStatus>('idle');
  const callIdRef = useRef<string | null>(null);
  const peerRef = useRef<CallPeer | null>(null);
  const mediaRef = useRef<CallMedia>('audio');
  const isCallerRef = useRef(false);
  const pcRef = useRef<RTCPeerConnection | null>(null);
  const localStreamRef = useRef<MediaStream | null>(null);
  const remoteStreamRef = useRef<MediaStream | null>(null);
  const iceServersRef = useRef<RTCIceServer[]>(FALLBACK_ICE_SERVERS);
  const pendingIceRef = useRef<RTCIceCandidateInit[]>([]);
  const startedAtRef = useRef<number | null>(null);
  const mutedRef = useRef(false);
  const cameraOffRef = useRef(false);
  const cancelPendingRef = useRef(false);
  const cancelFallbackRef = useRef<number | null>(null);
  const acceptingRef = useRef(false);
  const disconnectTimerRef = useRef<number | null>(null);
  const ringRef = useRef<{ ctx: AudioContext; timer: number } | null>(null);

  const updateCall = useCallback((patch: Partial<CallState>) => {
    if (patch.status) statusRef.current = patch.status;
    setCall((prev) => ({ ...prev, ...patch }));
  }, []);

  const stopRingtone = useCallback(() => {
    const ring = ringRef.current;
    if (!ring) return;
    ringRef.current = null;
    window.clearInterval(ring.timer);
    try {
      void ring.ctx.close();
    } catch {
      // ignore
    }
  }, []);

  const startRingtone = useCallback(() => {
    stopRingtone();
    try {
      const AudioCtor =
        window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!AudioCtor) return;
      const ctx = new AudioCtor();
      playRingPulse(ctx);
      const timer = window.setInterval(() => playRingPulse(ctx), 1800);
      ringRef.current = { ctx, timer };
    } catch {
      // ignore
    }
  }, [stopRingtone]);

  const cleanupCall = useCallback(() => {
    stopRingtone();
    if (disconnectTimerRef.current) {
      window.clearTimeout(disconnectTimerRef.current);
      disconnectTimerRef.current = null;
    }
    if (cancelFallbackRef.current) {
      window.clearTimeout(cancelFallbackRef.current);
      cancelFallbackRef.current = null;
    }
    const pc = pcRef.current;
    if (pc) {
      pc.onicecandidate = null;
      pc.ontrack = null;
      pc.onconnectionstatechange = null;
      try {
        pc.close();
      } catch {
        // ignore
      }
      pcRef.current = null;
    }
    const local = localStreamRef.current;
    if (local) {
      local.getTracks().forEach((track) => track.stop());
      localStreamRef.current = null;
    }
    remoteStreamRef.current = null;
    pendingIceRef.current = [];
    callIdRef.current = null;
    peerRef.current = null;
    mediaRef.current = 'audio';
    isCallerRef.current = false;
    startedAtRef.current = null;
    mutedRef.current = false;
    cameraOffRef.current = false;
    cancelPendingRef.current = false;
    acceptingRef.current = false;
    updateCall({ ...INITIAL_STATE });
  }, [stopRingtone, updateCall]);

  const fetchIceServers = useCallback(async (): Promise<RTCIceServer[]> => {
    try {
      if (!token) throw new Error('missing token');
      const response = await authService.getIceConfig(token);
      if (response && Array.isArray(response.iceServers) && response.iceServers.length > 0) {
        return response.iceServers as RTCIceServer[];
      }
    } catch (error) {
      console.warn('[Call] 获取 ICE 配置失败，回退公共 STUN:', error);
    }
    return FALLBACK_ICE_SERVERS;
  }, [token]);

  const getLocalMedia = useCallback(async (media: CallMedia): Promise<MediaStream> => {
    if (!navigator.mediaDevices?.getUserMedia) {
      throw new Error('当前页面无法使用麦克风/摄像头（需要 HTTPS 或 localhost）');
    }
    const constraints: MediaStreamConstraints =
      media === 'video'
        ? {
            audio: true,
            video: { width: { ideal: 1280 }, height: { ideal: 720 }, facingMode: 'user' },
          }
        : { audio: true, video: false };
    return navigator.mediaDevices.getUserMedia(constraints);
  }, []);

  const flushPendingIce = async (pc: RTCPeerConnection) => {
    const queue = pendingIceRef.current;
    pendingIceRef.current = [];
    for (const candidate of queue) {
      try {
        await pc.addIceCandidate(candidate);
      } catch (error) {
        console.warn('[Call] 添加缓存 ICE 失败:', error);
      }
    }
  };

  const createPeerConnection = useCallback((): RTCPeerConnection => {
    if (pcRef.current) return pcRef.current;
    const pc = new RTCPeerConnection({ iceServers: iceServersRef.current });
    pcRef.current = pc;

    pc.onicecandidate = (event) => {
      if (event.candidate && socket && callIdRef.current) {
        socket.emit('call:ice', { callId: callIdRef.current, candidate: event.candidate.toJSON() });
      }
    };
    pc.ontrack = (event) => {
      const stream = event.streams[0] ?? new MediaStream([event.track]);
      remoteStreamRef.current = stream;
      setCall((prev) => ({ ...prev, remoteStream: stream }));
    };
    pc.onconnectionstatechange = () => {
      if (pcRef.current !== pc) return;
      const state = pc.connectionState;
      if (state === 'connected') {
        if (disconnectTimerRef.current) {
          window.clearTimeout(disconnectTimerRef.current);
          disconnectTimerRef.current = null;
        }
        if (!startedAtRef.current) startedAtRef.current = Date.now();
        statusRef.current = 'active';
        setCall((prev) => ({ ...prev, status: 'active', startedAt: startedAtRef.current }));
      } else if (state === 'disconnected') {
        if (!disconnectTimerRef.current) {
          disconnectTimerRef.current = window.setTimeout(() => {
            disconnectTimerRef.current = null;
            if (pcRef.current === pc && pc.connectionState === 'disconnected') {
              const id = callIdRef.current;
              if (id && socket) socket.emit('call:hangup', { callId: id });
              showToast('通话连接已断开', 'error');
              cleanupCall();
            }
          }, 8000);
        }
      } else if (state === 'failed') {
        const id = callIdRef.current;
        if (id && socket) socket.emit('call:hangup', { callId: id });
        showToast('通话连接失败', 'error');
        cleanupCall();
      }
    };

    const local = localStreamRef.current;
    if (local) {
      local.getTracks().forEach((track) => pc.addTrack(track, local));
    }
    return pc;
  }, [cleanupCall, showToast, socket]);

  const startCall = useCallback(async (peer: CallPeer, media: CallMedia) => {
    if (!user || !socket || !socket.connected) {
      showToast('聊天服务未连接，请稍后再试', 'error');
      return;
    }
    if (statusRef.current !== 'idle') {
      showToast('当前正在通话中', 'info');
      return;
    }
    updateCall({
      ...INITIAL_STATE,
      status: 'outgoing',
      peer,
      media,
      isCaller: true,
    });
    peerRef.current = peer;
    mediaRef.current = media;
    isCallerRef.current = true;
    callIdRef.current = null;
    cancelPendingRef.current = false;
    pendingIceRef.current = [];

    try {
      const [stream, servers] = await Promise.all([getLocalMedia(media), fetchIceServers()]);
      // 等待权限期间用户可能取消，或已离开登录态
      if ((statusRef.current as CallStatus) !== 'outgoing' || !isCallerRef.current || peerRef.current?.id !== peer.id) {
        stream.getTracks().forEach((track) => track.stop());
        return;
      }
      localStreamRef.current = stream;
      iceServersRef.current = servers;
      setCall((prev) => ({ ...prev, localStream: stream }));
      socket.emit('call:invite', { toUserId: peer.id, media });
    } catch (error) {
      showToast(mediaErrorMessage(error), 'error');
      cleanupCall();
    }
  }, [cleanupCall, fetchIceServers, getLocalMedia, showToast, socket, updateCall, user]);

  const acceptCall = useCallback(async () => {
    if (!socket || acceptingRef.current || statusRef.current !== 'incoming' || !callIdRef.current) return;
    acceptingRef.current = true;
    stopRingtone();
    const media = mediaRef.current;
    try {
      const [stream, servers] = await Promise.all([getLocalMedia(media), fetchIceServers()]);
      if (statusRef.current !== 'incoming' || !callIdRef.current || !socket) {
        stream.getTracks().forEach((track) => track.stop());
        return;
      }
      localStreamRef.current = stream;
      iceServersRef.current = servers;
      mutedRef.current = false;
      cameraOffRef.current = false;
      updateCall({ localStream: stream, status: 'connecting', muted: false, cameraOff: false });
      createPeerConnection();
      socket.emit('call:accept', { callId: callIdRef.current });
    } catch (error) {
      const id = callIdRef.current;
      if (id && socket) socket.emit('call:reject', { callId: id });
      showToast(mediaErrorMessage(error), 'error');
      cleanupCall();
    }
  }, [cleanupCall, createPeerConnection, fetchIceServers, getLocalMedia, showToast, socket, stopRingtone, updateCall]);

  const rejectCall = useCallback(() => {
    if (statusRef.current !== 'incoming') return;
    const id = callIdRef.current;
    if (id && socket) socket.emit('call:reject', { callId: id });
    cleanupCall();
  }, [cleanupCall, socket]);

  const hangup = useCallback(() => {
    const id = callIdRef.current;
    if (id && socket) socket.emit('call:hangup', { callId: id });
    cleanupCall();
  }, [cleanupCall, socket]);

  const cancelCall = useCallback(() => {
    if (statusRef.current === 'incoming') {
      rejectCall();
      return;
    }
    if (statusRef.current !== 'outgoing' && statusRef.current !== 'connecting') {
      hangup();
      return;
    }
    const id = callIdRef.current;
    if (id) {
      if (socket) socket.emit('call:cancel', { callId: id });
      cleanupCall();
      return;
    }
    // invite 已发出但还没收到 call:ringing（callId 尚未下发）：等 ringing 到达后立刻取消
    cancelPendingRef.current = true;
    if (cancelFallbackRef.current) window.clearTimeout(cancelFallbackRef.current);
    cancelFallbackRef.current = window.setTimeout(() => {
      cleanupCall();
    }, 3000);
  }, [cleanupCall, hangup, rejectCall, socket]);

  const toggleMute = useCallback(() => {
    const stream = localStreamRef.current;
    if (!stream) return;
    const next = !mutedRef.current;
    mutedRef.current = next;
    stream.getAudioTracks().forEach((track) => {
      track.enabled = !next;
    });
    updateCall({ muted: next });
  }, [updateCall]);

  const toggleCamera = useCallback(() => {
    const stream = localStreamRef.current;
    if (!stream || mediaRef.current !== 'video') return;
    const next = !cameraOffRef.current;
    cameraOffRef.current = next;
    stream.getVideoTracks().forEach((track) => {
      track.enabled = !next;
    });
    updateCall({ cameraOff: next });
  }, [updateCall]);

  useEffect(() => {
    if (!socket) return;

    const onRinging = (data: { callId: string; toUserId: number; media: CallMedia; expiresAt: number }) => {
      if (statusRef.current !== 'outgoing' || !isCallerRef.current) return;
      callIdRef.current = data.callId;
      if (cancelPendingRef.current) {
        cancelPendingRef.current = false;
        if (cancelFallbackRef.current) {
          window.clearTimeout(cancelFallbackRef.current);
          cancelFallbackRef.current = null;
        }
        socket.emit('call:cancel', { callId: data.callId });
        cleanupCall();
        return;
      }
      updateCall({ callId: data.callId, media: data.media });
    };

    const onIncoming = (data: {
      callId: string;
      fromUser: { id: number; username: string; nickname: string; avatar: string; type: string };
      media: CallMedia;
      expiresAt: number;
    }) => {
      if (statusRef.current !== 'idle') return;
      const peer: CallPeer = {
        id: Number(data.fromUser.id),
        nickname: data.fromUser.nickname || data.fromUser.username || '对方',
        avatar: data.fromUser.avatar || undefined,
      };
      callIdRef.current = data.callId;
      peerRef.current = peer;
      mediaRef.current = data.media;
      isCallerRef.current = false;
      pendingIceRef.current = [];
      localStreamRef.current = null;
      startedAtRef.current = null;
      updateCall({
        ...INITIAL_STATE,
        status: 'incoming',
        callId: data.callId,
        peer,
        media: data.media,
        isCaller: false,
      });
      startRingtone();
    };

    const onAccepted = async (data: { callId: string }) => {
      if (data.callId !== callIdRef.current || !isCallerRef.current || statusRef.current !== 'outgoing') return;
      stopRingtone();
      updateCall({ status: 'connecting' });
      try {
        const pc = createPeerConnection();
        const offer = await pc.createOffer();
        await pc.setLocalDescription(offer);
        if (callIdRef.current !== data.callId) return;
        socket.emit('call:offer', { callId: data.callId, sdp: offer.sdp });
      } catch (error) {
        console.error('[Call] 创建 offer 失败:', error);
        showToast('无法建立通话连接', 'error');
        if (callIdRef.current) socket.emit('call:hangup', { callId: callIdRef.current });
        cleanupCall();
      }
    };

    const onOffer = async (data: { callId: string; sdp: string }) => {
      if (data.callId !== callIdRef.current || isCallerRef.current) return;
      try {
        const pc = createPeerConnection();
        await pc.setRemoteDescription({ type: 'offer', sdp: data.sdp });
        await flushPendingIce(pc);
        const answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        if (callIdRef.current !== data.callId) return;
        socket.emit('call:answer', { callId: data.callId, sdp: answer.sdp });
      } catch (error) {
        console.error('[Call] 处理 offer 失败:', error);
        showToast('无法建立通话连接', 'error');
        if (callIdRef.current) socket.emit('call:hangup', { callId: callIdRef.current });
        cleanupCall();
      }
    };

    const onAnswer = async (data: { callId: string; sdp: string }) => {
      if (data.callId !== callIdRef.current || !isCallerRef.current) return;
      const pc = pcRef.current;
      if (!pc) return;
      try {
        await pc.setRemoteDescription({ type: 'answer', sdp: data.sdp });
        await flushPendingIce(pc);
      } catch (error) {
        console.error('[Call] 设置 answer 失败:', error);
        showToast('无法建立通话连接', 'error');
        socket.emit('call:hangup', { callId: data.callId });
        cleanupCall();
      }
    };

    const onIce = async (data: { callId: string; candidate: RTCIceCandidateInit }) => {
      if (data.callId !== callIdRef.current) return;
      const pc = pcRef.current;
      if (!pc || !pc.remoteDescription || !pc.remoteDescription.type) {
        pendingIceRef.current.push(data.candidate);
        return;
      }
      try {
        await pc.addIceCandidate(data.candidate);
      } catch (error) {
        console.warn('[Call] 添加 ICE 失败:', error);
      }
    };

    const onRejected = (data: { callId: string }) => {
      if (data.callId !== callIdRef.current) return;
      showToast('对方已拒绝通话', 'info');
      cleanupCall();
    };

    const onCancelled = (data: { callId: string }) => {
      if (data.callId !== callIdRef.current) return;
      if (statusRef.current === 'incoming') showToast('对方已取消通话', 'info');
      cleanupCall();
    };

    const onEnded = (data: { callId: string; reason: string; durationSec: number }) => {
      if (callIdRef.current && data.callId !== callIdRef.current) return;
      const wasIncoming = statusRef.current === 'incoming';
      if (data.reason === 'answered_elsewhere') {
        if (wasIncoming) showToast('已在其他设备接听', 'info');
      } else if (data.reason === 'missed') {
        if (wasIncoming) showToast('未接来电', 'info');
      } else if (data.reason === 'disconnected') {
        if (statusRef.current !== 'idle') showToast('通话已中断', 'error');
      } else if (data.reason === 'rejected' && wasIncoming) {
        // 其他管理员设备收到拒接通知时静默关闭
      }
      cleanupCall();
    };

    const onTimeout = (data: { callId?: string }) => {
      if (data.callId && callIdRef.current && data.callId !== callIdRef.current) return;
      showToast('对方无人接听', 'info');
      cleanupCall();
    };

    const onUnavailable = (data: { callId?: string }) => {
      if (data.callId && callIdRef.current && data.callId !== callIdRef.current) return;
      showToast('对方不在线，暂时无法接通', 'info');
      cleanupCall();
    };

    const onBusy = (data: { callId?: string }) => {
      if (data.callId && callIdRef.current && data.callId !== callIdRef.current) return;
      showToast('对方正在通话中', 'info');
      cleanupCall();
    };

    const onError = (data: { callId?: string; message: string }) => {
      if (data.callId && callIdRef.current && data.callId !== callIdRef.current) return;
      showToast(data.message || '通话出错', 'error');
      if (statusRef.current !== 'idle') {
        const id = callIdRef.current;
        if (id && socket) socket.emit('call:hangup', { callId: id });
        cleanupCall();
      }
    };

    const onDisconnect = () => {
      if (statusRef.current !== 'idle') {
        showToast('连接已断开，通话结束', 'error');
        cleanupCall();
      }
    };

    socket.on('call:ringing', onRinging);
    socket.on('call:incoming', onIncoming);
    socket.on('call:accepted', onAccepted);
    socket.on('call:offer', onOffer);
    socket.on('call:answer', onAnswer);
    socket.on('call:ice', onIce);
    socket.on('call:rejected', onRejected);
    socket.on('call:cancelled', onCancelled);
    socket.on('call:ended', onEnded);
    socket.on('call:timeout', onTimeout);
    socket.on('call:unavailable', onUnavailable);
    socket.on('call:busy', onBusy);
    socket.on('call:error', onError);
    socket.on('disconnect', onDisconnect);

    return () => {
      socket.off('call:ringing', onRinging);
      socket.off('call:incoming', onIncoming);
      socket.off('call:accepted', onAccepted);
      socket.off('call:offer', onOffer);
      socket.off('call:answer', onAnswer);
      socket.off('call:ice', onIce);
      socket.off('call:rejected', onRejected);
      socket.off('call:cancelled', onCancelled);
      socket.off('call:ended', onEnded);
      socket.off('call:timeout', onTimeout);
      socket.off('call:unavailable', onUnavailable);
      socket.off('call:busy', onBusy);
      socket.off('call:error', onError);
      socket.off('disconnect', onDisconnect);
    };
  }, [cleanupCall, createPeerConnection, showToast, socket, startRingtone, stopRingtone, updateCall]);

  useEffect(() => {
    return () => {
      cleanupCall();
    };
  }, [cleanupCall]);

  const value: CallContextValue = {
    call,
    startCall,
    acceptCall,
    rejectCall,
    cancelCall,
    hangup,
    toggleMute,
    toggleCamera,
  };

  return <CallContext.Provider value={value}>{children}</CallContext.Provider>;
};

export const useCall = () => {
  const context = useContext(CallContext);
  if (context === undefined) {
    throw new Error('useCall must be used within a CallProvider');
  }
  return context;
};
