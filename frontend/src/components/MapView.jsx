import React, { useState, useEffect, useRef, useCallback } from 'react';
import { MapContainer, TileLayer, Marker, Popup, Polygon, Polyline, Tooltip, useMap } from 'react-leaflet';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import { RATNAGIRI_RIVERS } from '../utils/riverCoordinates';
import { loadGoogleMaps, GOOGLE_MAPS_API_KEY } from '../utils/googleMapsLoader';

// --- LEAFLET ICONS & HELPERS ---
const RecenterMap = ({ center }) => {
  const map = useMap();
  useEffect(() => {
    if (center && center[0] && center[1]) {
      map.flyTo(center, 10, { duration: 1.2 });
      map.invalidateSize();
    }
  }, [center, map]);
  return null;
};

const LeafletModalResizer = () => {
  const map = useMap();
  useEffect(() => {
    const t = setTimeout(() => map.invalidateSize(), 200);
    return () => clearTimeout(t);
  }, [map]);
  return null;
};

// 📍 Taluka Location Pin for Leaflet
const createTalukaPinIcon = (riskLevel, isSelected, talukaName = '') => {
  let color = '#16a34a';
  if (riskLevel === 'High') color = '#dc2626';
  else if (riskLevel === 'Medium') color = '#d97706';

  const pulseRing = isSelected
    ? `<div style="position: absolute; top: -2px; left: 50%; transform: translateX(-50%); width: 34px; height: 34px; border-radius: 50%; background: ${color}44; animation: userPinPulse 1.8s infinite; pointer-events: none;"></div>`
    : '';

  const labelHtml = talukaName
    ? `<div style="
        position: absolute;
        top: 38px;
        left: 50%;
        transform: translateX(-50%);
        background: #0f172a;
        color: #ffffff;
        font-size: 10px;
        font-weight: 800;
        padding: 2px 7px;
        border-radius: 4px;
        white-space: nowrap;
        box-shadow: 0 2px 6px rgba(0,0,0,0.35);
        border: 1.5px solid ${color};
        letter-spacing: 0.4px;
        pointer-events: none;
        z-index: 5;
      ">${talukaName}</div>`
    : '';

  const svgHtml = `
    <div style="position: relative; width: 30px; height: 56px; display: flex; flex-direction: column; align-items: center;">
      ${pulseRing}
      <svg width="28" height="38" viewBox="0 0 28 38" xmlns="http://www.w3.org/2000/svg" style="filter: drop-shadow(0 3px 6px rgba(0,0,0,0.35));">
        <path d="M14 0C6.268 0 0 6.268 0 14c0 10.5 14 24 14 24s14-13.5 14-24C28 6.268 21.732 0 14 0Z" fill="${color}" stroke="#ffffff" stroke-width="2"/>
        <circle cx="14" cy="13" r="6" fill="#ffffff" />
        <circle cx="14" cy="13" r="3.5" fill="${color}" />
      </svg>
      ${labelHtml}
    </div>
  `;

  return L.divIcon({
    html: svgHtml,
    className: `custom-map-pin ${isSelected ? 'pin-selected' : ''}`,
    iconSize: [60, 56],
    iconAnchor: [30, 38],
    popupAnchor: [0, -38]
  });
};

// 📍 User GPS Location Pin for Leaflet
const createUserPinIcon = () => {
  const svgHtml = `
    <div class="user-pin-container">
      <div class="user-pin-pulse"></div>
      <svg width="32" height="44" viewBox="0 0 30 42" xmlns="http://www.w3.org/2000/svg" style="filter: drop-shadow(0 3px 6px rgba(0,0,0,0.35));">
        <path d="M15 0C6.71573 0 0 6.71573 0 15C0 26.25 15 42 15 42C15 42 30 26.25 30 15C30 6.71573 23.2843 0 15 0Z" fill="#0284c7" stroke="#ffffff" stroke-width="2.5"/>
        <circle cx="15" cy="15" r="7" fill="#ffffff" />
        <circle cx="15" cy="15" r="4" fill="#0284c7" />
      </svg>
    </div>
  `;

  return L.divIcon({
    html: svgHtml,
    className: 'custom-map-pin user-map-pin',
    iconSize: [32, 44],
    iconAnchor: [16, 44],
    popupAnchor: [0, -40]
  });
};

// 🏠 Safe Zone Pin for Leaflet
const createShelterPinIcon = (status = 'Active') => {
  let color = '#059669';
  let emblem = '🏠';

  const st = (status || '').toLowerCase();
  if (st.includes('temp') || st.includes('unavailable')) {
    color = '#d97706';
    emblem = '⚠️';
  } else if (st.includes('close')) {
    color = '#64748b';
    emblem = '⛔';
  } else if (st.includes('full')) {
    color = '#dc2626';
    emblem = '🔴';
  }

  const svgHtml = `
    <div style="position: relative; width: 34px; height: 42px; display: flex; flex-direction: column; align-items: center; filter: drop-shadow(0 3px 6px rgba(0,0,0,0.35));">
      <div style="
        background: ${color};
        color: #ffffff;
        border: 2px solid #ffffff;
        border-radius: 8px;
        width: 32px;
        height: 32px;
        display: flex;
        align-items: center;
        justify-content: center;
        font-size: 15px;
        box-shadow: inset 0 1px 0 rgba(255,255,255,0.35);
      ">
        ${emblem}
      </div>
      <div style="
        width: 0;
        height: 0;
        border-left: 6px solid transparent;
        border-right: 6px solid transparent;
        border-top: 7px solid ${color};
        margin-top: -1px;
      "></div>
    </div>
  `;
  return L.divIcon({
    html: svgHtml,
    className: 'custom-shelter-pin',
    iconSize: [34, 42],
    iconAnchor: [17, 39],
    popupAnchor: [0, -38]
  });
};

// 🛡️ Team Pin for Leaflet
const createTeamPinIcon = () => {
  const svgHtml = `
    <div style="background: #0284c7; color: #ffffff; border: 2px solid #ffffff; border-radius: 6px; width: 34px; height: 34px; display: flex; align-items: center; justify-content: center; box-shadow: 0 2px 8px rgba(2, 132, 199, 0.35); font-size: 16px;">
      🛡️
    </div>
  `;
  return L.divIcon({
    html: svgHtml,
    className: 'custom-team-pin',
    iconSize: [34, 34],
    iconAnchor: [17, 17],
    popupAnchor: [0, -20]
  });
};

// --- GOOGLE MAPS SVG ICONS ---
const createGoogleTalukaIcon = (gMaps, riskLevel, isSelected) => {
  let color = '#16a34a';
  if (riskLevel === 'High') color = '#dc2626';
  else if (riskLevel === 'Medium') color = '#d97706';

  const svg = `
    <svg width="34" height="46" viewBox="0 0 34 46" xmlns="http://www.w3.org/2000/svg">
      <defs>
        <filter id="gshadow" x="-20%" y="-10%" width="140%" height="130%">
          <feDropShadow dx="0" dy="3" stdDeviation="2.5" flood-color="#000000" flood-opacity="0.4"/>
        </filter>
      </defs>
      <path d="M17 2C8.71 2 2 8.71 2 17c0 12 15 26 15 26s15-14 15-26c0-8.29-6.71-15-15-15z" 
            fill="${color}" stroke="#ffffff" stroke-width="${isSelected ? '3' : '2'}" filter="url(#gshadow)"/>
      <circle cx="17" cy="17" r="7" fill="#ffffff"/>
      <circle cx="17" cy="17" r="4" fill="${color}"/>
    </svg>
  `;
  return {
    url: `data:image/svg+xml;charset=UTF-8,${encodeURIComponent(svg)}`,
    scaledSize: gMaps?.Size ? new gMaps.Size(34, 46) : undefined,
    anchor: gMaps?.Point ? new gMaps.Point(17, 44) : undefined
  };
};

const createGoogleShelterIcon = (gMaps, status = 'Active') => {
  let color = '#059669';
  let emblem = '🏠';

  const st = (status || '').toLowerCase();
  if (st.includes('temp') || st.includes('unavailable')) {
    color = '#d97706';
    emblem = '⚠️';
  } else if (st.includes('close')) {
    color = '#64748b';
    emblem = '⛔';
  } else if (st.includes('full')) {
    color = '#dc2626';
    emblem = '🔴';
  }

  const svg = `
    <svg width="36" height="48" viewBox="0 0 36 48" xmlns="http://www.w3.org/2000/svg">
      <defs>
        <filter id="sshadow" x="-20%" y="-10%" width="140%" height="130%">
          <feDropShadow dx="0" dy="3" stdDeviation="2.5" flood-color="#000000" flood-opacity="0.4"/>
        </filter>
      </defs>
      <path d="M18 2C9.16 2 2 9.16 2 18c0 13 16 27 16 27s16-14 16-27C34 9.16 26.84 2 18 2z" 
            fill="${color}" stroke="#ffffff" stroke-width="2.2" filter="url(#sshadow)"/>
      <circle cx="18" cy="18" r="9" fill="#ffffff"/>
      <text x="18" y="22" font-size="11" text-anchor="middle" font-family="Arial, sans-serif" font-weight="bold">${emblem}</text>
    </svg>
  `;
  return {
    url: `data:image/svg+xml;charset=UTF-8,${encodeURIComponent(svg)}`,
    scaledSize: gMaps?.Size ? new gMaps.Size(36, 48) : undefined,
    anchor: gMaps?.Point ? new gMaps.Point(18, 46) : undefined
  };
};

const createGoogleTeamIcon = (gMaps) => {
  const svg = `
    <svg width="36" height="36" viewBox="0 0 36 36" xmlns="http://www.w3.org/2000/svg">
      <rect x="2" y="2" width="32" height="32" rx="8" fill="#0284c7" stroke="#ffffff" stroke-width="2.5"/>
      <text x="18" y="24" font-size="16" text-anchor="middle" font-family="Arial, sans-serif">🛡️</text>
    </svg>
  `;
  return {
    url: `data:image/svg+xml;charset=UTF-8,${encodeURIComponent(svg)}`,
    scaledSize: gMaps?.Size ? new gMaps.Size(36, 36) : undefined,
    anchor: gMaps?.Point ? new gMaps.Point(18, 18) : undefined
  };
};

const createGoogleUserIcon = (gMaps) => {
  const svg = `
    <svg width="34" height="46" viewBox="0 0 34 46" xmlns="http://www.w3.org/2000/svg">
      <circle cx="17" cy="17" r="16" fill="#0284c7" fill-opacity="0.3"/>
      <path d="M17 4C10.37 4 5 9.37 5 16c0 10 12 24 12 24s12-14 12-24c0-6.63-5.37-12-12-12z" 
            fill="#0284c7" stroke="#ffffff" stroke-width="2.5"/>
      <circle cx="17" cy="16" r="6" fill="#ffffff"/>
      <circle cx="17" cy="16" r="3.5" fill="#0284c7"/>
    </svg>
  `;
  return {
    url: `data:image/svg+xml;charset=UTF-8,${encodeURIComponent(svg)}`,
    scaledSize: gMaps?.Size ? new gMaps.Size(34, 46) : undefined,
    anchor: gMaps?.Point ? new gMaps.Point(17, 42) : undefined
  };
};

const getIncidentVisualMeta = (inc) => {
  const st = String(inc?.status || 'pending_verification').toLowerCase();
  if (st === 'community_reported' || st === 'unverified') {
    return {
      color: '#f97316',
      badgeBg: '#ffedd5',
      badgeColor: '#9a3412',
      label: 'COMMUNITY REPORT • UNVERIFIED',
      emblem: '!'
    };
  }
  if (st === 'verified') {
    return {
      color: '#dc2626',
      badgeBg: '#fee2e2',
      badgeColor: '#991b1b',
      label: inc?.official_warning ? 'VERIFIED OFFICIAL HAZARD' : 'AUTHORITY VERIFIED',
      emblem: '✓'
    };
  }
  if (st === 'in_progress') {
    return {
      color: '#0284c7',
      badgeBg: '#e0f2fe',
      badgeColor: '#0369a1',
      label: 'RESPONSE IN PROGRESS',
      emblem: '⚙'
    };
  }
  if (st === 'resolved') {
    return {
      color: '#16a34a',
      badgeBg: '#dcfce7',
      badgeColor: '#166534',
      label: 'RESOLVED',
      emblem: '✓'
    };
  }
  return {
    color: '#64748b',
    badgeBg: '#f1f5f9',
    badgeColor: '#334155',
    label: 'PENDING VERIFICATION',
    emblem: '⏳'
  };
};

const createIncidentPinIcon = (inc) => {
  const meta = getIncidentVisualMeta(inc);
  const pulse = inc?.status === 'community_reported'
    ? `<div style="position:absolute;top:-2px;left:-2px;width:36px;height:36px;border-radius:50%;background:${meta.color}44;animation:userPinPulse 1.6s infinite;pointer-events:none;"></div>`
    : '';
  return L.divIcon({
    html: `
      <div style="position:relative;width:32px;height:32px;display:flex;align-items:center;justify-content:center;">
        ${pulse}
        <div style="width:28px;height:28px;border-radius:50%;background:${meta.color};border:2.5px solid #ffffff;box-shadow:0 3px 8px rgba(0,0,0,0.35);display:flex;align-items:center;justify-content:center;color:#ffffff;font-weight:900;font-size:13px;">
          ${meta.emblem}
        </div>
      </div>
    `,
    className: 'custom-incident-pin',
    iconSize: [32, 32],
    iconAnchor: [16, 16],
    popupAnchor: [0, -16]
  });
};

const createGoogleIncidentIcon = (gMaps, inc) => {
  const meta = getIncidentVisualMeta(inc);
  const svg = `
    <svg width="32" height="32" viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg">
      <circle cx="16" cy="16" r="14" fill="${meta.color}" stroke="#ffffff" stroke-width="2.5"/>
      <text x="16" y="21" font-size="14" text-anchor="middle" fill="#ffffff" font-family="Arial, sans-serif" font-weight="bold">${meta.emblem}</text>
    </svg>
  `;
  return {
    url: `data:image/svg+xml;charset=UTF-8,${encodeURIComponent(svg)}`,
    scaledSize: gMaps?.Size ? new gMaps.Size(32, 32) : undefined,
    anchor: gMaps?.Point ? new gMaps.Point(16, 16) : undefined
  };
};

export const MapView = ({
  talukas = [],
  selectedTaluka,
  allTalukaData = {},
  userLocation,
  onSelectTaluka,
  shelters = [],
  resourceTeams = [],
  incidents = [],
  onConfirmIncident = null,
  simulationPolygon = null,
  simulationDetails = null,
  mode = 'citizen', // 'citizen' or 'authority'
  title = null,
  subtitle = null
}) => {
  const defaultCenter = [17.3, 73.35];

  const selectedTalukaObj = talukas.find((t) => t.name.toLowerCase() === (selectedTaluka || '').toLowerCase());
  const activeCenter = selectedTalukaObj
    ? [selectedTalukaObj.lat, selectedTalukaObj.long]
    : userLocation?.lat && userLocation?.long
      ? [userLocation.lat, userLocation.long]
      : defaultCenter;

  const isAuthority = mode === 'authority';

  // Map Engine: 'google' by default, or 'satellite' (Leaflet Esri), 'osm' (Leaflet OpenStreetMap)
  const [activeEngine, setActiveEngine] = useState('google');
  const [googleAuthError, setGoogleAuthError] = useState(false);

  // Google Maps DOM container ref & instance ref
  const googleMapRef = useRef(null);
  const googleMapInstanceRef = useRef(null);
  const googleMarkersRef = useRef([]);
  const googleOverlaysRef = useRef([]);
  const googleInfoWindowRef = useRef(null);

  // Filter incidents safely: Citizen map NEVER displays pending_verification or rejected reports
  const mapIncidents = React.useMemo(() => {
    const publicStatuses = new Set(['community_reported', 'verified', 'in_progress', 'resolved']);
    return (incidents || []).filter((inc) => {
      const iLat = Number(inc?.latitude ?? inc?.lat);
      const iLng = Number(inc?.longitude ?? inc?.long);
      if (!Number.isFinite(iLat) || !Number.isFinite(iLng)) return false;
      const st = String(inc?.status || '').toLowerCase();
      return isAuthority ? st !== 'rejected' : publicStatuses.has(st);
    });
  }, [incidents, isAuthority]);

  // Expose global taluka select & community confirm handlers for Google Maps InfoWindow buttons
  useEffect(() => {
    window.__sahaaySelectTaluka = (name) => {
      if (onSelectTaluka) onSelectTaluka(name);
    };
    window.__sahaayConfirmIncident = (incidentId, voteType) => {
      if (onConfirmIncident) onConfirmIncident(incidentId, voteType);
    };
    return () => {
      delete window.__sahaaySelectTaluka;
      delete window.__sahaayConfirmIncident;
    };
  }, [onSelectTaluka, onConfirmIncident]);

  // Global auth failure catch for Google Maps
  useEffect(() => {
    window.gm_authFailure = () => {
      console.warn('Google Maps auth error detected on main map. Automatically switching to High-Res Satellite GIS Engine.');
      setGoogleAuthError(true);
      setActiveEngine('satellite');
    };
  }, []);

  // Cleanup helper for Google Maps overlays
  const clearGoogleMapEntities = () => {
    googleMarkersRef.current.forEach((m) => m.setMap(null));
    googleMarkersRef.current = [];
    googleOverlaysRef.current.forEach((o) => o.setMap(null));
    googleOverlaysRef.current = [];
  };

  // Initialize or re-render Google Map
  useEffect(() => {
    if (activeEngine !== 'google' || googleAuthError) return;

    let isMounted = true;

    loadGoogleMaps(GOOGLE_MAPS_API_KEY)
      .then((gMaps) => {
        if (!isMounted || !googleMapRef.current) return;

        // Create or reuse Google Map instance
        if (!googleMapInstanceRef.current || !googleMapRef.current.hasChildNodes()) {
          const map = new gMaps.Map(googleMapRef.current, {
            center: { lat: activeCenter[0], lng: activeCenter[1] },
            zoom: selectedTalukaObj ? 11 : 9,
            minZoom: 6,
            maxZoom: 20,
            mapTypeId: gMaps.MapTypeId.HYBRID,
            gestureHandling: 'greedy', // Fluid mousewheel zooming
            zoomControl: true,
            mapTypeControl: true,
            mapTypeControlOptions: {
              style: gMaps.MapTypeControlStyle.DROPDOWN_MENU,
              position: gMaps.ControlPosition.TOP_RIGHT
            },
            streetViewControl: false,
            fullscreenControl: true
          });

          googleMapInstanceRef.current = map;
          googleInfoWindowRef.current = new gMaps.InfoWindow();
        } else {
          // Pan smoothly to active taluka center
          googleMapInstanceRef.current.panTo({ lat: activeCenter[0], lng: activeCenter[1] });
        }

        const map = googleMapInstanceRef.current;
        const infoWindow = googleInfoWindowRef.current;

        // Ensure canvas recalculates viewport and renders tiles immediately
        gMaps.event.trigger(map, 'resize');

        // Clear previous markers & overlays
        clearGoogleMapEntities();

        // 1. RENDER TALUKA MARKERS
        talukas.forEach((t) => {
          const data = allTalukaData[t.name] || {};
          const riskLevel = data.risk?.risk_level || 'Low';
          const prob = data.risk?.probability ?? 0;
          const isSelected = (t.name || '').toLowerCase() === (selectedTaluka || '').toLowerCase();
          const weather = data.weather?.current || {};

          const marker = new gMaps.Marker({
            position: { lat: t.lat, lng: t.long },
            map: map,
            icon: createGoogleTalukaIcon(gMaps, riskLevel, isSelected),
            title: `${t.name} Taluka (${riskLevel} Risk)`
          });

          const contentString = `
            <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; padding: 4px; min-width: 190px;">
              <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px;">
                <strong style="font-size: 14px; color: #0f172a;">📍 ${t.name} Taluka</strong>
                <span style="font-size: 11px; font-weight: 800; padding: 2px 6px; border-radius: 4px; background: ${riskLevel === 'High' ? '#fee2e2' : (riskLevel === 'Medium' ? '#fef3c7' : '#dcfce7')}; color: ${riskLevel === 'High' ? '#991b1b' : (riskLevel === 'Medium' ? '#92400e' : '#166534')};">
                  ${riskLevel.toUpperCase()} RISK
                </span>
              </div>
              <div style="background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 6px; padding: 6px; font-size: 12px; margin-bottom: 8px;">
                <div style="display: flex; justify-content: space-between; margin-bottom: 3px;">
                  <span style="color: #64748b;">Flood Probability:</span>
                  <strong>${prob}%</strong>
                </div>
                <div style="display: flex; justify-content: space-between; margin-bottom: 3px;">
                  <span style="color: #64748b;">24h Rainfall:</span>
                  <strong>${weather.rainfall_24h ?? 0} mm</strong>
                </div>
                <div style="display: flex; justify-content: space-between;">
                  <span style="color: #64748b;">Temperature:</span>
                  <strong>${weather.temperature ?? 28} °C</strong>
                </div>
              </div>
              <button onclick="window.__sahaaySelectTaluka('${t.name}')" style="width: 100%; background: #0284c7; color: #ffffff; border: none; padding: 6px; border-radius: 4px; font-weight: 800; font-size: 11px; cursor: pointer;">
                ${isSelected ? 'CURRENTLY SELECTED' : `SELECT ${t.name.toUpperCase()} SECTOR`}
              </button>
            </div>
          `;

          marker.addListener('click', () => {
            if (onSelectTaluka) onSelectTaluka(t.name);
            infoWindow.setContent(contentString);
            infoWindow.open(map, marker);
          });

          googleMarkersRef.current.push(marker);
        });

        // 2. RENDER SAFE ZONE / RELIEF SHELTERS
        shelters.forEach((s) => {
          const isClosed = (s.status || '').toLowerCase() === 'closed';
          if (!isAuthority && isClosed) return;

          const pLat = Number(s.latitude ?? s.lat);
          const pLng = Number(s.longitude ?? s.long);
          if (!pLat || !pLng || isNaN(pLat) || isNaN(pLng)) return;

          const totalCap = Number(s.capacity ?? s.total_capacity ?? 100);
          const occ = Number(s.current_occupancy ?? s.occupied_beds ?? 0);
          const avail = Number(s.available_beds ?? Math.max(0, totalCap - occ));
          const occPercent = Math.min(100, Math.round((occ / totalCap) * 100));
          const zoneType = s.zone_type || s.type || 'Safe Zone';
          const statusStr = s.status || 'Active';
          const priorityStr = s.priority || 'Medium';
          const facList = Array.isArray(s.facilities) ? s.facilities : [];

          const marker = new gMaps.Marker({
            position: { lat: pLat, lng: pLng },
            map: map,
            icon: createGoogleShelterIcon(gMaps, statusStr),
            title: `Safe Zone: ${s.name} (${avail} beds free)`
          });

          const facHtml = facList.length > 0
            ? `<div style="display: flex; flex-wrap: wrap; gap: 3px; margin-top: 6px;">
                ${facList.map(f => `<span style="font-size: 10px; background: #eff6ff; color: #1e40af; padding: 2px 5px; border-radius: 3px; font-weight: 700;">✓ ${f}</span>`).join('')}
               </div>`
            : '';

          const contentString = `
            <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; padding: 4px; min-width: 220px;">
              <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 4px;">
                <span style="font-size: 10px; font-weight: 800; background: #ecfdf5; color: #059669; padding: 2px 6px; border-radius: 4px;">
                  🏠 ${zoneType.toUpperCase()}
                </span>
                <span style="font-size: 10px; font-weight: 800; padding: 2px 6px; border-radius: 4px; background: ${statusStr === 'Active' ? '#dcfce7' : (statusStr === 'Full' ? '#fee2e2' : '#fef3c7')}; color: ${statusStr === 'Active' ? '#166534' : (statusStr === 'Full' ? '#991b1b' : '#92400e')};">
                  ${statusStr.toUpperCase()}
                </span>
              </div>
              <h4 style="font-size: 14px; font-weight: 800; color: #0f172a; margin: 4px 0 2px 0;">${s.name}</h4>
              <p style="font-size: 11px; color: #64748b; margin: 0 0 6px 0;">📍 ${s.address || `${s.taluka} Sector, Ratnagiri`}</p>
              
              <div style="background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 6px; padding: 6px; font-size: 11px;">
                <div style="display: flex; justify-content: space-between; margin-bottom: 3px;">
                  <span>Bed Capacity:</span>
                  <strong>${occ} / ${totalCap} beds (${occPercent}%)</strong>
                </div>
                <div style="width: 100%; height: 5px; background: #e2e8f0; border-radius: 3px; overflow: hidden; margin-bottom: 4px;">
                  <div style="width: ${occPercent}%; height: 100%; background: ${occPercent > 90 ? '#dc2626' : (occPercent > 70 ? '#f59e0b' : '#16a34a')};"></div>
                </div>
                <div style="display: flex; justify-content: space-between; color: #059669; font-weight: 800; margin-bottom: 3px;">
                  <span>Available Space:</span>
                  <span>${avail} open beds</span>
                </div>
                <div style="display: flex; justify-content: space-between; color: #64748b;">
                  <span>Priority:</span>
                  <strong style="color: ${priorityStr === 'High' ? '#dc2626' : '#0f172a'};">${priorityStr}</strong>
                </div>
                <div style="margin-top: 3px;">
                  Contact: <strong>${s.contact_number || s.contact || s.emergency_contact || '+91 94220 12345'}</strong>
                </div>
              </div>
              ${facHtml}
            </div>
          `;

          marker.addListener('click', () => {
            infoWindow.setContent(contentString);
            infoWindow.open(map, marker);
          });

          googleMarkersRef.current.push(marker);
        });

        // 3. RENDER DEPLOYED RESCUE TEAMS (Authority Mode)
        if (isAuthority) {
          resourceTeams.forEach((team) => {
            const teamTaluka = talukas.find(t => t.name.toLowerCase() === (team.current_taluka || '').toLowerCase());
            if (!teamTaluka) return;
            const teamPos = { lat: teamTaluka.lat + 0.012, lng: teamTaluka.long + 0.015 };

            const marker = new gMaps.Marker({
              position: teamPos,
              map: map,
              icon: createGoogleTeamIcon(gMaps),
              title: `Deployed Unit: ${team.name}`
            });

            const contentString = `
              <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; padding: 4px; min-width: 180px;">
                <span style="font-size: 10px; font-weight: 800; background: #e0f2fe; color: #0369a1; padding: 2px 6px; border-radius: 4px;">
                  DEPLOYED RESCUE UNIT
                </span>
                <h4 style="font-size: 13px; font-weight: 800; color: #0f172a; margin: 4px 0 6px 0;">${team.name}</h4>
                <div style="font-size: 11px; color: #334155; line-height: 1.5;">
                  <div>Sector: <strong>${team.current_taluka}</strong></div>
                  <div>Personnel: <strong>${team.personnel} responders</strong></div>
                  <div>Boats: <strong>${team.boats} rescue boats</strong></div>
                  <div>Status: <strong style="color: #059669;">${team.status}</strong></div>
                  <div>Commander: <strong>${team.commander}</strong></div>
                </div>
              </div>
            `;

            marker.addListener('click', () => {
              infoWindow.setContent(contentString);
              infoWindow.open(map, marker);
            });

            googleMarkersRef.current.push(marker);
          });
        }

        // 4. RENDER USER LIVE GPS PIN
        if (userLocation?.lat && userLocation?.long) {
          const marker = new gMaps.Marker({
            position: { lat: userLocation.lat, lng: userLocation.long },
            map: map,
            icon: createGoogleUserIcon(gMaps),
            title: 'Your Live GPS Location'
          });

          const contentString = `
            <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; padding: 4px; min-width: 170px;">
              <span style="font-size: 10px; font-weight: 800; background: #0284c7; color: #ffffff; padding: 2px 6px; border-radius: 4px;">
                YOUR LIVE GPS
              </span>
              <div style="font-size: 11px; color: #334155; margin: 6px 0;">
                <div>Coordinates: <strong>${userLocation.lat.toFixed(4)}, ${userLocation.long.toFixed(4)}</strong></div>
                ${userLocation.nearestTaluka ? `<div>Nearest Taluka: <strong>${userLocation.nearestTaluka} (${userLocation.distanceKm || 0} km)</strong></div>` : ''}
              </div>
              ${userLocation.nearestTaluka ? `<button onclick="window.__sahaaySelectTaluka('${userLocation.nearestTaluka}')" style="width: 100%; background: #0284c7; color: #ffffff; border: none; padding: 5px; border-radius: 4px; font-weight: 800; font-size: 11px; cursor: pointer;">SELECT ${userLocation.nearestTaluka.toUpperCase()}</button>` : ''}
            </div>
          `;

          marker.addListener('click', () => {
            infoWindow.setContent(contentString);
            infoWindow.open(map, marker);
          });

          googleMarkersRef.current.push(marker);
        }

        // 5. RENDER RIVER POLYLINES
        RATNAGIRI_RIVERS.forEach((river) => {
          const isTalukaActive = selectedTaluka && (
            river.taluka.toLowerCase() === selectedTaluka.toLowerCase() ||
            river.talukaId === selectedTaluka.toLowerCase()
          );

          const talukaRisk = allTalukaData[river.taluka]?.risk?.risk_level || 'Low';
          const riverColor = talukaRisk === 'High' ? '#ef4444' : (talukaRisk === 'Medium' ? '#f59e0b' : '#0284c7');
          const googleCoords = river.coordinates.map((c) => ({ lat: c[0], lng: c[1] }));

          // Water glow underlay
          const glowPolyline = new gMaps.Polyline({
            path: googleCoords,
            geodesic: true,
            strokeColor: isTalukaActive ? '#0284c7' : '#38bdf8',
            strokeOpacity: isTalukaActive ? 0.45 : 0.25,
            strokeWeight: isTalukaActive ? 8 : 5,
            map: map
          });
          googleOverlaysRef.current.push(glowPolyline);

          // Core river stream line
          const riverPolyline = new gMaps.Polyline({
            path: googleCoords,
            geodesic: true,
            strokeColor: riverColor,
            strokeOpacity: 0.9,
            strokeWeight: isTalukaActive ? 4 : 3,
            map: map
          });

          const contentString = `
            <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; padding: 4px; min-width: 200px;">
              <div style="display: flex; align-items: center; gap: 4px; margin-bottom: 4px;">
                <span style="font-size: 10px; font-weight: 800; background: #e0f2fe; color: #0369a1; padding: 2px 6px; border-radius: 4px;">
                  🌊 GLOFAS RIVER BASIN
                </span>
                <span style="font-size: 11px; color: #64748b;">${river.taluka}</span>
              </div>
              <h4 style="font-size: 13px; font-weight: 800; color: #0f172a; margin: 4px 0;">${river.name}</h4>
              <p style="font-size: 11px; color: #475569; margin: 0 0 6px 0; line-height: 1.4;">${river.description}</p>
              <div style="background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 6px; padding: 6px; font-size: 11px; margin-bottom: 6px;">
                <div style="display: flex; justify-content: space-between; margin-bottom: 2px;">
                  <span style="color: #16a34a; font-weight: 700;">Normal Flow:</span>
                  <strong>${river.normal_flow}</strong>
                </div>
                <div style="display: flex; justify-content: space-between; margin-bottom: 2px;">
                  <span style="color: #d97706; font-weight: 700;">Warning Mark:</span>
                  <strong>${river.warning_mark} m³/s</strong>
                </div>
                <div style="display: flex; justify-content: space-between;">
                  <span style="color: #dc2626; font-weight: 700;">Danger Mark:</span>
                  <strong>${river.danger_mark} m³/s</strong>
                </div>
              </div>
              <button onclick="window.__sahaaySelectTaluka('${river.taluka}')" style="width: 100%; background: #0284c7; color: #ffffff; border: none; padding: 5px; border-radius: 4px; font-weight: 800; font-size: 11px; cursor: pointer;">
                MONITOR ${river.taluka.toUpperCase()} TELEMETRY
              </button>
            </div>
          `;

          riverPolyline.addListener('click', (e) => {
            infoWindow.setContent(contentString);
            infoWindow.setPosition(e.latLng);
            infoWindow.open(map);
          });

          googleOverlaysRef.current.push(riverPolyline);
        });

        // 6. RENDER FLOOD SIMULATION POLYGON
        if (simulationPolygon && simulationPolygon.length > 0) {
          const simCoords = simulationPolygon.map((c) => ({ lat: c[0], lng: c[1] }));
          const polygon = new gMaps.Polygon({
            paths: simCoords,
            strokeColor: isAuthority ? '#06b6d4' : '#0284c7',
            strokeOpacity: 0.9,
            strokeWeight: 2,
            fillColor: isAuthority ? '#f43f5e' : '#0284c7',
            fillOpacity: 0.45,
            map: map
          });

          const contentString = `
            <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; padding: 4px;">
              <strong style="color: #dc2626; font-size: 13px;">⚠️ Simulated Flood Inundation Zone</strong>
              <div style="font-size: 12px; margin-top: 4px; color: #334155; line-height: 1.4;">
                ${simulationDetails?.time_step || 'Active Time Step'}<br />
                Water Rise: <strong>+${simulationDetails?.water_rise_meters || 1.2} m</strong><br />
                Radius: <strong>${simulationDetails?.inundation_radius_km || 2.5} km</strong>
              </div>
            </div>
          `;

          polygon.addListener('click', (e) => {
            infoWindow.setContent(contentString);
            infoWindow.setPosition(e.latLng);
            infoWindow.open(map);
          });

          googleOverlaysRef.current.push(polygon);
        }

        // 7. RENDER RISK-CLASSIFIED CITIZEN INCIDENT MARKERS
        mapIncidents.forEach((inc) => {
          const iLat = Number(inc.latitude ?? inc.lat);
          const iLng = Number(inc.longitude ?? inc.long);
          const meta = getIncidentVisualMeta(inc);
          const marker = new gMaps.Marker({
            position: { lat: iLat, lng: iLng },
            map: map,
            icon: createGoogleIncidentIcon(gMaps, inc),
            title: `${meta.label}: ${inc.title || inc.category}`
          });

          const unverifiedNote = inc.status === 'community_reported'
            ? `<div style="background:#ffedd5;color:#9a3412;padding:4px 6px;border-radius:4px;font-size:10px;font-weight:700;margin-bottom:6px;">⚠️ Unverified citizen report — NOT an official disaster warning.</div>`
            : '';
          const staleNote = inc.is_stale
            ? `<div style="background:#fef3c7;color:#92400e;padding:4px 6px;border-radius:4px;font-size:10px;font-weight:700;margin-bottom:6px;">🕒 Flagged stale — awaiting revalidation</div>`
            : '';
          const confirmBtns = onConfirmIncident
            ? `<div style="display:flex;gap:4px;flex-wrap:wrap;margin-top:6px;">
                <button onclick="window.__sahaayConfirmIncident('${inc.id}','confirm')" style="background:#ecfdf5;color:#065f46;border:1px solid #86efac;padding:3px 6px;border-radius:4px;font-size:10px;font-weight:700;cursor:pointer;">👍 Confirm (${inc.confirm_count || 0})</button>
                <button onclick="window.__sahaayConfirmIncident('${inc.id}','worsened')" style="background:#fff7ed;color:#9a3412;border:1px solid #fdba74;padding:3px 6px;border-radius:4px;font-size:10px;font-weight:700;cursor:pointer;">📈 Worsened (${inc.worsened_count || 0})</button>
                <button onclick="window.__sahaayConfirmIncident('${inc.id}','inaccurate')" style="background:#fef2f2;color:#991b1b;border:1px solid #fca5a5;padding:3px 6px;border-radius:4px;font-size:10px;font-weight:700;cursor:pointer;">⚑ Inaccurate (${inc.inaccurate_count || 0})</button>
              </div>`
            : '';

          const contentString = `
            <div style="font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;padding:4px;min-width:210px;max-width:260px;">
              <span style="display:inline-block;font-size:10px;font-weight:800;background:${meta.badgeBg};color:${meta.badgeColor};padding:2px 6px;border-radius:4px;margin-bottom:4px;">${meta.label}</span>
              ${unverifiedNote}
              ${staleNote}
              <h4 style="font-size:13px;font-weight:800;color:#0f172a;margin:2px 0;">${inc.title || inc.category}</h4>
              <div style="font-size:11px;color:#475569;margin-bottom:4px;">${inc.taluka} • ${inc.category} (${inc.severity})</div>
              <p style="font-size:11px;color:#334155;margin:0 0 4px 0;">${inc.description || ''}</p>
              ${confirmBtns}
            </div>
          `;
          marker.addListener('click', () => {
            infoWindow.setContent(contentString);
            infoWindow.open(map, marker);
          });
          googleMarkersRef.current.push(marker);
        });
      })
      .catch((err) => {
        console.warn('Google Maps rendering note:', err);
      });

    return () => {
      isMounted = false;
    };
  }, [
    activeEngine,
    googleAuthError,
    talukas,
    selectedTaluka,
    allTalukaData,
    shelters,
    resourceTeams,
    mapIncidents,
    onConfirmIncident,
    userLocation,
    simulationPolygon,
    simulationDetails,
    isAuthority,
    activeCenter
  ]);

  return (
    <div className="map-card">
      <div className="map-card-header">
        <div>
          <h3 className="map-title">
            {title || (isAuthority ? 'TACTICAL GIS RADAR' : 'GIS SPECTRUM RADAR')}
          </h3>
          <span className="map-subtitle">
            {subtitle || (activeEngine === 'google'
              ? '// POWERED BY GOOGLE MAPS PLATFORM'
              : (isAuthority ? '// RATNAGIRI HIGH-RES SATELLITE HYBRID' : '// RATNAGIRI DISTRICT SATELLITE OVERLAY'))}
          </span>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem', flexWrap: 'wrap' }}>
          {/* Map Engine / Layer Switcher */}
          <div style={{ display: 'flex', alignItems: 'center', background: '#f1f5f9', padding: '2px', borderRadius: '6px', border: '1px solid #cbd5e1' }}>
            <button
              onClick={() => {
                setGoogleAuthError(false);
                setActiveEngine('google');
              }}
              style={{
                background: activeEngine === 'google' ? '#16a34a' : 'transparent',
                color: activeEngine === 'google' ? '#ffffff' : '#475569',
                border: 'none',
                borderRadius: '4px',
                padding: '3px 8px',
                fontSize: '0.68rem',
                fontWeight: '800',
                cursor: 'pointer',
                transition: 'all 0.15s ease',
                display: 'flex',
                alignItems: 'center',
                gap: '3px'
              }}
            >
              🗺️ GOOGLE MAPS
            </button>
            <button
              onClick={() => setActiveEngine('satellite')}
              style={{
                background: activeEngine === 'satellite' ? '#0284c7' : 'transparent',
                color: activeEngine === 'satellite' ? '#ffffff' : '#475569',
                border: 'none',
                borderRadius: '4px',
                padding: '3px 8px',
                fontSize: '0.68rem',
                fontWeight: '800',
                cursor: 'pointer',
                transition: 'all 0.15s ease'
              }}
            >
              🛰️ SATELLITE GIS
            </button>
            <button
              onClick={() => setActiveEngine('osm')}
              style={{
                background: activeEngine === 'osm' ? '#0284c7' : 'transparent',
                color: activeEngine === 'osm' ? '#ffffff' : '#475569',
                border: 'none',
                borderRadius: '4px',
                padding: '3px 8px',
                fontSize: '0.68rem',
                fontWeight: '800',
                cursor: 'pointer',
                transition: 'all 0.15s ease'
              }}
            >
              🗺️ STREET
            </button>
          </div>

          <div className="map-legend">
            {userLocation && <span className="legend-pin pin-user">YOU</span>}
            <span className="legend-pin pin-low">📍 LOW</span>
            <span className="legend-pin pin-medium">📍 MED</span>
            <span className="legend-pin pin-high">📍 HIGH</span>
            <span style={{ fontSize: '0.75rem', fontWeight: '800', color: '#0284c7', display: 'flex', alignItems: 'center', gap: '0.25rem' }}>
              <span style={{ display: 'inline-block', width: '14px', height: '4px', background: '#0284c7', borderRadius: '2px' }} />
              🌊 RIVERS
            </span>
            {shelters.length > 0 && (
              <span style={{ fontSize: '0.75rem', fontWeight: '800', color: '#059669', display: 'flex', alignItems: 'center', gap: '0.25rem' }}>
                🏠 SAFE SHELTERS
              </span>
            )}
            {isAuthority && resourceTeams.length > 0 && (
              <span style={{ fontSize: '0.75rem', fontWeight: '700', color: '#38bdf8', display: 'flex', alignItems: 'center', gap: '0.2rem' }}>
                🛡️ TEAMS
              </span>
            )}
            {mapIncidents.length > 0 && (
              <>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#f97316', display: 'flex', alignItems: 'center', gap: '0.2rem' }}>
                  🟠 UNVERIFIED COMMUNITY
                </span>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#dc2626', display: 'flex', alignItems: 'center', gap: '0.2rem' }}>
                  🔴 VERIFIED INCIDENT
                </span>
              </>
            )}
          </div>
        </div>
      </div>

      <div className="map-container-wrapper" style={{ height: isAuthority ? '460px' : '420px', minHeight: isAuthority ? '460px' : '420px', position: 'relative' }}>
        {/* ENGINE 1: GOOGLE MAPS PLATFORM (DEFAULT FOR BOTH CITIZEN & AUTHORITY) */}
        <div
          ref={googleMapRef}
          style={{
            display: activeEngine === 'google' ? 'block' : 'none',
            position: 'absolute',
            top: 0,
            left: 0,
            width: '100%',
            height: '100%',
            minHeight: isAuthority ? '460px' : '420px',
            borderRadius: '6px',
            overflow: 'hidden'
          }}
        />

        {/* ENGINE 2: RESILIENT SATELLITE & OSM GIS ENGINE */}
        {activeEngine !== 'google' && (
          <MapContainer
            center={defaultCenter}
            zoom={9}
            scrollWheelZoom={true}
            className="leaflet-map"
            style={{ height: '100%', width: '100%' }}
          >
            {activeEngine === 'satellite' ? (
              <>
                <TileLayer
                  attribution='&copy; <a href="https://www.esri.com/">Esri</a>'
                  url="https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"
                  maxZoom={19}
                />
                <TileLayer
                  url="https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}"
                  maxZoom={19}
                  opacity={0.9}
                />
              </>
            ) : (
              <TileLayer
                attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'
                url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
                maxZoom={19}
              />
            )}

            <LeafletModalResizer />
            <RecenterMap center={activeCenter} />

            {/* Simulated Inundation Flood Polygon */}
            {simulationPolygon && simulationPolygon.length > 0 && (
              <Polygon
                positions={simulationPolygon}
                pathOptions={{
                  color: isAuthority ? '#06b6d4' : '#0284c7',
                  fillColor: isAuthority ? '#f43f5e' : '#0284c7',
                  fillOpacity: 0.45,
                  weight: 2,
                  dashArray: '4, 6'
                }}
              >
                <Popup>
                  <div style={{ padding: '0.5rem', fontFamily: 'sans-serif' }}>
                    <strong style={{ color: '#dc2626' }}>⚠️ Simulated Flood Inundation Zone</strong>
                    <div style={{ fontSize: '0.8rem', marginTop: '0.3rem', color: '#334155' }}>
                      {simulationDetails?.time_step || 'Active Time Step'}<br />
                      Water Rise: <strong>+{simulationDetails?.water_rise_meters || 1.2} m</strong><br />
                      Radius: <strong>{simulationDetails?.inundation_radius_km || 2.5} km</strong>
                    </div>
                  </div>
                </Popup>
              </Polygon>
            )}

            {/* GloFAS River Basin Polylines */}
            {RATNAGIRI_RIVERS.map((river) => {
              const isTalukaActive = selectedTaluka && (
                river.taluka.toLowerCase() === selectedTaluka.toLowerCase() ||
                river.talukaId === selectedTaluka.toLowerCase()
              );

              const talukaRisk = allTalukaData[river.taluka]?.risk?.risk_level || 'Low';
              const riverColor = talukaRisk === 'High' ? '#ef4444' : (talukaRisk === 'Medium' ? '#f59e0b' : '#0284c7');

              return (
                <React.Fragment key={river.id}>
                  <Polyline
                    positions={river.coordinates}
                    pathOptions={{
                      color: isTalukaActive ? '#0284c7' : '#38bdf8',
                      weight: isTalukaActive ? 8 : 5,
                      opacity: isTalukaActive ? 0.45 : 0.3,
                      lineCap: 'round',
                      lineJoin: 'round'
                    }}
                  />
                  <Polyline
                    positions={river.coordinates}
                    pathOptions={{
                      color: riverColor,
                      weight: isTalukaActive ? 4 : 3,
                      opacity: 0.85,
                      lineCap: 'round',
                      lineJoin: 'round'
                    }}
                  >
                    <Tooltip sticky direction="top" offset={[0, -10]}>
                      <div style={{ fontWeight: '800', fontSize: '0.78rem', color: '#0f172a' }}>
                        🌊 {river.name}
                      </div>
                      <div style={{ fontSize: '0.7rem', color: '#64748b' }}>
                        {river.taluka} Basin • Normal: {river.normal_flow} • Danger: {river.danger_mark} m³/s
                      </div>
                    </Tooltip>
                    <Popup className="custom-popup">
                      <div className="popup-content" style={{ minWidth: '220px' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem', marginBottom: '0.4rem' }}>
                          <span style={{ fontSize: '0.7rem', fontWeight: '800', background: '#e0f2fe', color: '#0369a1', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
                            🌊 GLOFAS RIVER BASIN
                          </span>
                          <span style={{ fontSize: '0.72rem', color: '#64748b' }}>{river.taluka}</span>
                        </div>
                        <h4 style={{ fontSize: '0.95rem', fontWeight: '800', color: '#0f172a', marginBottom: '0.25rem' }}>
                          {river.name}
                        </h4>
                        <p style={{ fontSize: '0.75rem', color: '#475569', marginBottom: '0.6rem', lineHeight: '1.4' }}>
                          {river.description}
                        </p>
                        <div style={{ background: '#f8fafc', padding: '0.45rem 0.6rem', borderRadius: '6px', fontSize: '0.75rem', marginBottom: '0.6rem', border: '1px solid #e2e8f0' }}>
                          <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '0.2rem' }}>
                            <span style={{ color: '#16a34a', fontWeight: '700' }}>Normal Flow:</span>
                            <strong>{river.normal_flow}</strong>
                          </div>
                          <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '0.2rem' }}>
                            <span style={{ color: '#d97706', fontWeight: '700' }}>Warning Mark:</span>
                            <strong>{river.warning_mark} m³/s</strong>
                          </div>
                          <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                            <span style={{ color: '#dc2626', fontWeight: '700' }}>Danger Mark:</span>
                            <strong>{river.danger_mark} m³/s</strong>
                          </div>
                        </div>
                        {onSelectTaluka && (
                          <button
                            className="popup-select-btn"
                            onClick={() => onSelectTaluka(river.taluka)}
                          >
                            MONITOR {river.taluka.toUpperCase()} TELEMETRY
                          </button>
                        )}
                      </div>
                    </Popup>
                  </Polyline>
                </React.Fragment>
              );
            })}

            {/* User GPS Location Marker */}
            {userLocation?.lat && userLocation?.long && (
              <Marker
                position={[userLocation.lat, userLocation.long]}
                icon={createUserPinIcon()}
              >
                <Popup className="custom-popup user-popup">
                  <div className="popup-content">
                    <span className="popup-badge badge-user">YOUR LIVE GPS</span>
                    <div className="popup-stats" style={{ marginTop: '0.5rem', marginBottom: '0.75rem' }}>
                      <div className="popup-stat-row">
                        <span>Coordinates:</span>
                        <strong>{userLocation.lat.toFixed(4)}, {userLocation.long.toFixed(4)}</strong>
                      </div>
                      {userLocation.nearestTaluka && (
                        <div className="popup-stat-row">
                          <span>Nearest Taluka:</span>
                          <strong>
                            {userLocation.nearestTaluka} {userLocation.distanceKm !== null ? `(${userLocation.distanceKm} km)` : ''}
                          </strong>
                        </div>
                      )}
                    </div>
                    {userLocation.nearestTaluka && onSelectTaluka && (
                      <button
                        className="popup-select-btn"
                        onClick={() => onSelectTaluka(userLocation.nearestTaluka)}
                      >
                        SELECT {userLocation.nearestTaluka.toUpperCase()}
                      </button>
                    )}
                  </div>
                </Popup>
              </Marker>
            )}

            {/* Safe Zone / Relief Shelters */}
            {shelters.map((s) => {
              const isClosed = (s.status || '').toLowerCase() === 'closed';
              if (!isAuthority && isClosed) return null;

              const posLat = Number(s.latitude ?? s.lat);
              const posLong = Number(s.longitude ?? s.long);
              if (!posLat || !posLong || isNaN(posLat) || isNaN(posLong)) return null;

              const totalCap = Number(s.capacity ?? s.total_capacity ?? 100);
              const occ = Number(s.current_occupancy ?? s.occupied_beds ?? 0);
              const avail = Number(s.available_beds ?? Math.max(0, totalCap - occ));
              const occPercent = Math.min(100, Math.round((occ / totalCap) * 100));
              const zoneType = s.zone_type || s.type || 'Safe Zone';
              const statusStr = s.status || 'Active';
              const priorityStr = s.priority || 'Medium';
              const facList = Array.isArray(s.facilities) ? s.facilities : [];

              return (
                <Marker
                  key={s.id}
                  position={[posLat, posLong]}
                  icon={createShelterPinIcon(statusStr)}
                >
                  <Tooltip direction="top" offset={[0, -38]}>
                    <div style={{ fontWeight: '800', fontSize: '0.78rem', color: '#065f46' }}>
                      🏠 {s.name}
                    </div>
                    <div style={{ fontSize: '0.7rem', color: '#475569' }}>
                      {s.taluka} • {zoneType} • {avail} beds open
                    </div>
                  </Tooltip>
                  <Popup className="custom-popup">
                    <div className="popup-content" style={{ minWidth: '220px' }}>
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.35rem', gap: '0.4rem' }}>
                        <span style={{ fontSize: '0.68rem', fontWeight: '800', background: '#ecfdf5', color: '#059669', padding: '0.15rem 0.45rem', borderRadius: '4px' }}>
                          🏠 {zoneType.toUpperCase()}
                        </span>
                        <span
                          style={{
                            fontSize: '0.65rem',
                            fontWeight: '800',
                            padding: '0.15rem 0.45rem',
                            borderRadius: '4px',
                            background: statusStr === 'Active' ? '#dcfce7' : (statusStr === 'Full' ? '#fee2e2' : '#fef3c7'),
                            color: statusStr === 'Active' ? '#166534' : (statusStr === 'Full' ? '#991b1b' : '#92400e')
                          }}
                        >
                          {statusStr.toUpperCase()}
                        </span>
                      </div>

                      <h4 style={{ fontSize: '0.95rem', fontWeight: '800', color: '#0f172a', marginBottom: '0.2rem' }}>
                        {s.name}
                      </h4>
                      <p style={{ fontSize: '0.75rem', color: '#64748b', marginBottom: '0.4rem' }}>
                        📍 {s.address || `${s.taluka} Sector, Ratnagiri`}
                      </p>

                      <div style={{ background: '#f8fafc', padding: '0.5rem 0.6rem', borderRadius: '6px', fontSize: '0.72rem', marginBottom: '0.4rem', border: '1px solid #e2e8f0', display: 'flex', flexDirection: 'column', gap: '0.25rem' }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', color: '#334155' }}>
                          <span>Capacity:</span>
                          <span><strong>{occ}</strong> / {totalCap} beds ({occPercent}%)</span>
                        </div>
                        <div style={{ width: '100%', height: '5px', background: '#e2e8f0', borderRadius: '3px', overflow: 'hidden' }}>
                          <div
                            style={{
                              width: `${occPercent}%`,
                              height: '100%',
                              background: occPercent > 90 ? '#dc2626' : (occPercent > 70 ? '#f59e0b' : '#16a34a')
                            }}
                          />
                        </div>
                        <div style={{ display: 'flex', justifyContent: 'space-between', color: '#059669', fontWeight: '800' }}>
                          <span>Available Space:</span>
                          <span>{avail} open beds</span>
                        </div>
                        {priorityStr && (
                          <div style={{ display: 'flex', justifyContent: 'space-between', color: '#64748b' }}>
                            <span>Priority:</span>
                            <span style={{ fontWeight: '700', color: priorityStr === 'High' ? '#dc2626' : '#0f172a' }}>{priorityStr}</span>
                          </div>
                        )}
                        <div>
                          Contact: <strong>{s.contact_number || s.contact || s.emergency_contact || '+91 94220 12345'}</strong>
                        </div>
                      </div>

                      {facList.length > 0 && (
                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.25rem', marginTop: '0.3rem' }}>
                          {facList.map((f) => (
                            <span key={f} style={{ fontSize: '0.62rem', background: '#eff6ff', color: '#1e40af', padding: '0.1rem 0.35rem', borderRadius: '3px', fontWeight: '700' }}>
                              ✓ {f}
                            </span>
                          ))}
                        </div>
                      )}
                    </div>
                  </Popup>
                </Marker>
              );
            })}

            {/* Deployed Rescue Teams (Authority Mode) */}
            {isAuthority && resourceTeams.map((team) => {
              const teamTaluka = talukas.find(t => t.name.toLowerCase() === team.current_taluka.toLowerCase());
              if (!teamTaluka) return null;
              const teamPos = [teamTaluka.lat + 0.012, teamTaluka.long + 0.015];
              return (
                <Marker
                  key={team.id}
                  position={teamPos}
                  icon={createTeamPinIcon()}
                >
                  <Popup className="custom-popup">
                    <div className="popup-content">
                      <span style={{ fontSize: '0.7rem', fontWeight: '800', background: '#e0f2fe', color: '#0369a1', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
                        DEPLOYED UNIT
                      </span>
                      <h4 style={{ fontSize: '0.95rem', fontWeight: '800', color: '#0f172a', marginTop: '0.4rem' }}>
                        {team.name}
                      </h4>
                      <div style={{ fontSize: '0.78rem', color: '#334155', marginTop: '0.3rem' }}>
                        <div>Taluka: <strong>{team.current_taluka}</strong></div>
                        <div>Personnel: <strong>{team.personnel} responders</strong></div>
                        <div>Boats: <strong>{team.boats} rescue boats</strong></div>
                        <div>Status: <span style={{ color: '#059669', fontWeight: '700' }}>{team.status}</span></div>
                        <div>Cmdr: <strong>{team.commander}</strong></div>
                      </div>
                    </div>
                  </Popup>
                </Marker>
              );
            })}

            {/* Risk-Classified Incidents (Community Unverified vs Verified) */}
            {mapIncidents.map((inc) => {
              const iLat = Number(inc.latitude ?? inc.lat);
              const iLng = Number(inc.longitude ?? inc.long);
              const meta = getIncidentVisualMeta(inc);
              return (
                <Marker
                  key={`inc-${inc.id}`}
                  position={[iLat, iLng]}
                  icon={createIncidentPinIcon(inc)}
                >
                  <Tooltip direction="top" offset={[0, -16]}>
                    <div style={{ fontWeight: '800', fontSize: '0.72rem', color: meta.badgeColor }}>
                      {meta.label}: {inc.title || inc.category}
                    </div>
                  </Tooltip>
                  <Popup className="custom-popup">
                    <div className="popup-content" style={{ maxWidth: '250px' }}>
                      <span style={{ display: 'inline-block', fontSize: '0.68rem', fontWeight: '800', background: meta.badgeBg, color: meta.badgeColor, padding: '2px 6px', borderRadius: '4px', marginBottom: '4px' }}>
                        {meta.label}
                      </span>
                      {inc.status === 'community_reported' && (
                        <div style={{ fontSize: '0.7rem', background: '#ffedd5', color: '#9a3412', padding: '4px 6px', borderRadius: '4px', fontWeight: '700', marginBottom: '4px' }}>
                          Citizen report (unverified) — NOT an official disaster warning.
                        </div>
                      )}
                      {inc.is_stale && (
                        <div style={{ fontSize: '0.7rem', background: '#fef3c7', color: '#92400e', padding: '4px 6px', borderRadius: '4px', fontWeight: '700', marginBottom: '4px' }}>
                          Flagged stale — needs revalidation
                        </div>
                      )}
                      <h4 style={{ fontSize: '0.92rem', fontWeight: '800', color: '#0f172a', margin: '2px 0' }}>
                        {inc.title || inc.category}
                      </h4>
                      <div style={{ fontSize: '0.74rem', color: '#475569', marginBottom: '4px' }}>
                        {inc.taluka} • {inc.category} ({inc.severity})
                      </div>
                      {(inc.location || inc.created_at || inc.timestamp) && (
                        <div style={{ fontSize: '0.7rem', color: '#64748b', marginBottom: '4px' }}>
                          {inc.location ? `📍 ${inc.location}` : ''}
                          {inc.location && (inc.created_at || inc.timestamp) ? ' • ' : ''}
                          {(inc.created_at || inc.timestamp)
                            ? `🕒 ${new Date(inc.created_at || inc.timestamp).toLocaleString([], { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' })}`
                            : ''}
                        </div>
                      )}
                      {inc.description && (
                        <p style={{ fontSize: '0.74rem', color: '#334155', margin: '0 0 6px 0' }}>
                          {inc.description}
                        </p>
                      )}
                      {inc.photo_url && (
                        <img
                          src={inc.photo_url}
                          alt={inc.title || inc.category}
                          style={{ width: '100%', height: '84px', objectFit: 'cover', borderRadius: '4px', marginBottom: '6px' }}
                        />
                      )}
                      {onConfirmIncident && ['community_reported', 'verified', 'in_progress'].includes(String(inc.status || '').toLowerCase()) && (
                        <div style={{ display: 'flex', gap: '4px', flexWrap: 'wrap', marginTop: '4px' }}>
                          <button
                            onClick={() => onConfirmIncident(inc.id, 'confirm')}
                            style={{ background: '#ecfdf5', color: '#065f46', border: '1px solid #86efac', padding: '3px 6px', borderRadius: '4px', fontSize: '0.68rem', fontWeight: '700', cursor: 'pointer' }}
                          >
                            👍 Confirm ({inc.confirm_count || 0})
                          </button>
                          <button
                            onClick={() => onConfirmIncident(inc.id, 'worsened')}
                            style={{ background: '#fff7ed', color: '#9a3412', border: '1px solid #fdba74', padding: '3px 6px', borderRadius: '4px', fontSize: '0.68rem', fontWeight: '700', cursor: 'pointer' }}
                          >
                            📈 Worsened ({inc.worsened_count || 0})
                          </button>
                          <button
                            onClick={() => onConfirmIncident(inc.id, 'inaccurate')}
                            style={{ background: '#fef2f2', color: '#991b1b', border: '1px solid #fca5a5', padding: '3px 6px', borderRadius: '4px', fontSize: '0.68rem', fontWeight: '700', cursor: 'pointer' }}
                          >
                            ⚑ Inaccurate ({inc.inaccurate_count || 0})
                          </button>
                        </div>
                      )}
                    </div>
                  </Popup>
                </Marker>
              );
            })}

            {/* 9 Talukas Markers */}
            {talukas.map((t) => {
              const data = allTalukaData[t.name] || {};
              const riskLevel = data.risk?.risk_level || 'Low';
              const prob = data.risk?.probability ?? 0;
              const isSelected = t.name === selectedTaluka;
              const weather = data.weather?.current || {};

              return (
                <Marker
                  key={t.name}
                  position={[t.lat, t.long]}
                  icon={createTalukaPinIcon(riskLevel, isSelected, t.name)}
                  eventHandlers={{
                    click: () => onSelectTaluka && onSelectTaluka(t.name)
                  }}
                >
                  <Tooltip direction="top" offset={[0, -40]}>
                    <div style={{ fontWeight: '800', fontSize: '0.75rem', color: '#0f172a' }}>
                      📍 {t.name} Taluka Sector ({riskLevel} Risk • {prob}%)
                    </div>
                  </Tooltip>
                  <Popup className="custom-popup">
                    <div className="popup-content">
                      <div className="popup-header">
                        <span className="popup-title">📍 {t.name} Taluka</span>
                        <span className={`popup-badge badge-${riskLevel.toLowerCase()}`}>
                          {riskLevel.toUpperCase()}
                        </span>
                      </div>

                      <div className="popup-stats">
                        <div className="popup-stat-row">
                          <span>Risk Probability:</span>
                          <strong>{prob}%</strong>
                        </div>
                        <div className="popup-stat-row">
                          <span>24h Rainfall:</span>
                          <strong>{weather.rainfall_24h ?? '--'} mm</strong>
                        </div>
                        <div className="popup-stat-row">
                          <span>Temperature:</span>
                          <strong>{weather.temperature ?? '--'} °C</strong>
                        </div>
                      </div>

                      {onSelectTaluka && (
                        <button
                          className="popup-select-btn"
                          onClick={() => onSelectTaluka(t.name)}
                        >
                          {isSelected ? 'CURRENTLY SELECTED' : `VIEW ${t.name.toUpperCase()} DETAILS`}
                        </button>
                      )}
                    </div>
                  </Popup>
                </Marker>
              );
            })}
          </MapContainer>
        )}
      </div>
    </div>
  );
};
