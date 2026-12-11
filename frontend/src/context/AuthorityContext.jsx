import React, { createContext, useContext, useState, useEffect, useCallback } from 'react';
import { fetchAuthorities } from '../services/api';
import { AUTHORITIES_LIST } from '../services/mockData';
import { signInAuthority, signOutAuthority } from '../services/supabaseClient';

const AuthorityContext = createContext(null);

export const AuthorityProvider = ({ children }) => {
  const [authorities, setAuthorities] = useState(AUTHORITIES_LIST);
  
  // Retrieve saved session or start as unauthenticated
  const [currentAuthority, setCurrentAuthority] = useState(() => {
    try {
      const saved = localStorage.getItem('sahaay_authority_user');
      if (saved) {
        return JSON.parse(saved);
      }
    } catch {
      // Fallback
    }
    return null; // Start at login page if not logged in
  });

  // Load latest authorities from API
  useEffect(() => {
    const loadAuthList = async () => {
      try {
        const list = await fetchAuthorities();
        if (list && list.length > 0) {
          setAuthorities(list);
          if (currentAuthority) {
            const matched = list.find(a => a.id === currentAuthority.id || (a.talukaId && a.talukaId === currentAuthority.talukaId));
            if (matched) {
              const merged = { ...matched, ...currentAuthority };
              setCurrentAuthority(merged);
              localStorage.setItem('sahaay_authority_user', JSON.stringify(merged));
            }
          }
        }
      } catch (err) {
        console.warn('Could not fetch authorities list:', err);
      }
    };
    loadAuthList();
  }, []);

  const loginAuthority = useCallback(async (scopeKey, userId, password) => {
    try {
      // 1. Authenticate with Supabase Auth
      const res = await signInAuthority({
        identifier: userId,
        password: password,
        talukaId: scopeKey === 'district' ? null : scopeKey
      });

      if (res && res.authority) {
        setCurrentAuthority(res.authority);
        return { success: true, user: res.authority };
      }
    } catch (supabaseErr) {
      console.warn('Supabase Auth error, checking local fallback:', supabaseErr);
      
      // Fallback for offline or local dev
      let target = null;
      if (scopeKey === 'district' || !scopeKey) {
        target = authorities.find(a => a.role === 'DISTRICT_AUTHORITY') || authorities[0];
      } else {
        const lowKey = scopeKey.toLowerCase().trim();
        target = authorities.find(a => (a.talukaId || '').toLowerCase() === lowKey) || authorities[0];
      }

      if (target) {
        const authSession = {
          ...target,
          loginTime: new Date().toISOString(),
          loggedInUserId: userId,
          email: `${userId}@ratnagiri.gov.in`
        };
        setCurrentAuthority(authSession);
        localStorage.setItem('sahaay_authority_user', JSON.stringify(authSession));
        return { success: true, user: authSession };
      }

      return { success: false, message: supabaseErr?.message || 'Authentication failed.' };
    }

    return { success: false, message: 'Invalid credentials or jurisdiction.' };
  }, [authorities]);

  const logoutAuthority = useCallback(async () => {
    try {
      await signOutAuthority();
    } catch (err) {
      console.error('Logout error:', err);
    } finally {
      setCurrentAuthority(null);
      localStorage.removeItem('sahaay_authority_user');
    }
  }, []);

  const switchAuthority = useCallback((authorityId) => {
    const found = authorities.find(a => a.id === authorityId) || authorities[0];
    const authSession = {
      ...found,
      loginTime: new Date().toISOString(),
      loggedInUserId: found.talukaId ? `tehsildar_${found.talukaId}` : 'ddmo_ratnagiri'
    };
    setCurrentAuthority(authSession);
    localStorage.setItem('sahaay_authority_user', JSON.stringify(authSession));
  }, [authorities]);

  const isDistrictAuthority = useCallback(() => {
    return currentAuthority?.role === 'DISTRICT_AUTHORITY';
  }, [currentAuthority]);

  const isTalukaAuthority = useCallback(() => {
    return currentAuthority?.role === 'TALUKA_AUTHORITY';
  }, [currentAuthority]);

  const canAccessTaluka = useCallback((targetTaluka) => {
    if (!targetTaluka || targetTaluka === 'all' || targetTaluka === 'district') {
      return isDistrictAuthority();
    }
    if (isDistrictAuthority()) {
      return true; // District can access all talukas
    }
    const tLow = String(targetTaluka).toLowerCase().trim();
    const myTalukaId = String(currentAuthority?.talukaId || '').toLowerCase().trim();
    return tLow === myTalukaId;
  }, [currentAuthority, isDistrictAuthority]);

  const getAuthorityTaluka = useCallback(() => {
    return currentAuthority?.talukaId || null;
  }, [currentAuthority]);

  const value = {
    currentAuthority,
    isAuthenticated: Boolean(currentAuthority),
    authorities,
    role: currentAuthority?.role || 'DISTRICT_AUTHORITY',
    talukaId: currentAuthority?.talukaId || null,
    loginAuthority,
    logoutAuthority,
    switchAuthority,
    isDistrictAuthority,
    isTalukaAuthority,
    canAccessTaluka,
    getAuthorityTaluka
  };

  return (
    <AuthorityContext.Provider value={value}>
      {children}
    </AuthorityContext.Provider>
  );
};

export const useAuthority = () => {
  const context = useContext(AuthorityContext);
  if (!context) {
    throw new Error('useAuthority must be used within an AuthorityProvider');
  }
  return context;
};
