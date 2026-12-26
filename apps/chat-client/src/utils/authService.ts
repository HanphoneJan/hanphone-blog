import axios from 'axios';
import { LoginResponse, UploadedFile } from '../types';
import {
  API_ENDPOINTS,
  FILE_ENDPOINTS,
  getIdEndpoint,
  getAuthHeaders,
  ERROR_MESSAGES
} from '../config/api';

function uploadErrorMessage(error: unknown): string {
  const err = error as any;
  const serverMessage = err?.response?.data?.message;
  if (typeof serverMessage === 'string' && serverMessage) return serverMessage;
  if (err?.code === 'ECONNABORTED') return '上传超时，请重试';
  if (err?.response) return '文件上传失败';
  return '网络异常，上传失败';
}

// 认证服务
export const authService = {
  // 用户登录
  async login(username: string, passwordmd5: string, extraInfo?: any): Promise<LoginResponse> {
    try {
      const response = await axios.post<LoginResponse>(API_ENDPOINTS.LOGIN, {
        username,
        password: passwordmd5,
        ...extraInfo
      });
      return response.data;
    } catch (error) {
      console.error('登录请求失败:', error);
      return { flag: false, message: ERROR_MESSAGES.LOGIN_FAILED };
    }
  },

  // 获取在线用户列表（仅管理员可用）
  async getOnlineUsers(token: string) {
    try {
      const response = await axios.get<any>(API_ENDPOINTS.USERS, {
        headers: getAuthHeaders(token),
      });
      return response.data;
    } catch (error) {
      console.error('获取用户列表失败:', error);
      return { success: false, message: ERROR_MESSAGES.GET_USERS_FAILED };
    }
  },

  // 获取所有用户列表（管理员专用）
  async getAllUsers(token: string) {
    try {
      const response = await axios.get<any>(API_ENDPOINTS.ALL_USERS, {
        headers: getAuthHeaders(token),
      });
      return response.data;
    } catch (error) {
      console.error('获取所有用户列表失败:', error);
      return { success: false, message: ERROR_MESSAGES.GET_ALL_USERS_FAILED };
    }
  },

  // 获取按最新消息时间排序的用户列表（管理员专用）
  async getUsersSortedByLatestMessage(token: string) {
    try {
      const response = await axios.get<any>(API_ENDPOINTS.USERS_SORTED, {
        headers: getAuthHeaders(token),
      });
      return response.data;
    } catch (error) {
      console.error('获取排序用户列表失败:', error);
      return { success: false, message: ERROR_MESSAGES.GET_SORTED_USERS_FAILED };
    }
  },

  // 管理员收件箱未读数（管理员专用）
  async getUnreadCounts(token: string) {
    try {
      const response = await axios.get<any>(API_ENDPOINTS.USERS_UNREAD, {
        headers: getAuthHeaders(token),
      });
      return response.data;
    } catch (error) {
      console.error('获取未读数列表失败:', error);
      return { success: false, unread: [] };
    }
  },

  // 获取与管理员的聊天记录（普通用户使用）
  async getMessagesWithAdmin(token: string) {
    try {
      const response = await axios.get<any>(API_ENDPOINTS.MESSAGES_ADMIN, {
        headers: getAuthHeaders(token),
      });
      return response.data;
    } catch (error) {
      console.error('获取聊天记录失败:', error);
      return { success: false, message: ERROR_MESSAGES.GET_MESSAGES_FAILED };
    }
  },

  // 获取与特定用户的聊天记录（管理员使用）
  async getMessagesWithUser(userId: number, token: string) {
    try {
      const response = await axios.get<any>(getIdEndpoint(API_ENDPOINTS.MESSAGES_USER_BASE, userId), {
        headers: getAuthHeaders(token),
      });
      return response.data;
    } catch (error) {
      console.error('获取聊天记录失败:', error);
      return { success: false, message: ERROR_MESSAGES.GET_MESSAGES_FAILED };
    }
  },

  // 获取管理员用户信息（userId=1000）
  async getAdminUserInfo(token: string) {
    try {
      const response = await axios.get<any>(API_ENDPOINTS.ADMIN_USER_INFO, {
        headers: getAuthHeaders(token),
      });
      return response.data;
    } catch (error) {
      console.error('获取管理员信息失败:', error);
      return { success: false, message: ERROR_MESSAGES.GET_ADMIN_INFO_FAILED };
    }
  },

  // 通话 ICE / TURN 临时凭证
  async getIceConfig(token: string) {
    const response = await axios.get<any>(API_ENDPOINTS.RTC_ICE, {
      headers: getAuthHeaders(token),
    });
    return response.data;
  },

  // 获取公共聊天历史
  async getPublicHistory(token: string | null, limit: number = 100) {
    try {
      const headers: Record<string, string> = {
        'Content-Type': 'application/json',
      };
      if (token) {
        headers['Authorization'] = `Bearer ${token}`;
      }
      const response = await axios.get<any>(
        `${API_ENDPOINTS.PUBLIC_HISTORY}?limit=${limit}`,
        { headers }
      );
      return response.data;
    } catch (error) {
      console.error('获取公共聊天历史失败:', error);
      return { success: false, message: '获取公共聊天历史失败' };
    }
  },

  // 上传聊天附件（单文件 ≤20MB）
  async uploadChatFile(
    token: string,
    file: File,
    onProgress?: (percent: number) => void,
    scope: 'private' | 'public' = 'private'
  ): Promise<{ success: boolean; file?: UploadedFile; message?: string }> {
    const form = new FormData();
    form.append('scope', scope);
    form.append('file', file);
    try {
      // 仓库根 node_modules 存在历史 @types/axios@0.9，会遮住 axios 1.x 的新配置项，这里显式放宽 options 类型
      const requestConfig: any = {
        headers: { Authorization: `Bearer ${token}` },
        timeout: 120000,
        onUploadProgress: (event: any) => {
          if (onProgress && event.total) {
            onProgress(Math.min(99, Math.round((event.loaded * 100) / event.total)));
          }
        },
      };
      const response = await axios.post<any>(API_ENDPOINTS.FILES, form, requestConfig);
      if (response.data?.success && response.data?.file) {
        return { success: true, file: response.data.file as UploadedFile };
      }
      return { success: false, message: response.data?.message || '文件上传失败' };
    } catch (error) {
      console.error('上传聊天附件失败:', error);
      return { success: false, message: uploadErrorMessage(error) };
    }
  },
};

/** 获取附件二进制内容：私信必须带 Authorization；图片预览走规范化 webp */
export async function fetchChatFileBlob(
  fileId: string,
  token: string | null,
  variant: 'preview' | 'original' = 'original',
  download = false
): Promise<Blob> {
  const url =
    variant === 'preview'
      ? FILE_ENDPOINTS.preview(fileId)
      : `${FILE_ENDPOINTS.file(fileId)}${download ? '?download=1' : ''}`;
  const headers: Record<string, string> = {};
  if (token) headers['Authorization'] = `Bearer ${token}`;
  const response = await fetch(url, { headers });
  if (!response.ok) {
    let message = variant === 'preview' ? '图片加载失败' : '文件加载失败';
    try {
      const data = await response.json();
      if (data?.message) message = data.message;
    } catch {
      // ignore
    }
    throw new Error(message);
  }
  return response.blob();
}

export default authService;