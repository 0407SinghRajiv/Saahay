import React, { useState, useEffect, useRef, useCallback } from 'react';
import { MapContainer, TileLayer, Marker, Popup, useMap, useMapEvents } from 'react-leaflet';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import {
  MapPin, Crosshair, Check, Layers, RefreshCw, ZoomIn,
  AlertTriangle, ExternalLink, Globe, Compass
} from 'lucide-react';
import { loadGoogleMaps, GOOGLE_MAPS_API_KEY } from '../../../utils/googleMapsLoader';

// --- LEAFLET ICONS & HELPERS ---
const createLeafletPickerPinIcon = () => {
  const svgHtml = `
    <div style="position: relative; width: 38px; height: 48px; display: flex; flex-direction: column; align-items: center; filter: drop-shadow(0 4px 8px rgba(0,0,0,0.45));">
      <div style="
        background: #16a34a;
        color: #ffffff;
        border: 2.5px solid #ffffff;
        border-radius: 50%;
        width: 36px;
        height: 36px;
        display: flex;
        align-items: center;
        justify-content: center;
        font-size: 17px;
        font-weight: 900;
        box-shadow: inset 0 2px 4px rgba(255,255,255,0.4);
      ">
        🏠
      </div>
      <div style="
        width: 0;
        height: 0;
        border-left: 7px solid transparent;
        border-right: 7px solid transparent;
        border-top: 10px solid #16a34a;
        margin-top: -2px;
      "></div>
    </div>
  `;
  return L.divIcon({
    html: svgHtml,
    className: 'custom-picker-pin',
    iconSize: [38, 48],
    iconAnchor: [19, 46],
    popupAnchor: [0, -44]
  });
};

// Ensures Leaflet recalculates viewport inside modals for fluid zooming
const LeafletModalResizer = () => {
  const map = useMap();
  useEffect(() => {
    const t1 = setTimeout(() => map.invalidateSize(), 150);
    const t2 = setTimeout(() => map.invalidateSize(), 450);
    const onResize = () => map.invalidateSize();
    window.addEventListener('resize', onResize);
    return () => {
      clearTimeout(t1);
      clearTimeout(t2);
      window.removeEventListener('resize', onResize);
    };
  }, [map]);
  return null;
};

// Handles map click & marker drag in Leaflet
const LeafletClickHandler = ({ selectedPos, onSelectLocation }) => {
  useMapEvents({
    click(e) {
      const lat = parseFloat(e.latlng.lat.toFixed(5));
      const lng = parseFloat(e.latlng.lng.toFixed(5));
      onSelectLocation(lat, lng);
    }
  });

  if (!selectedPos || !selectedPos[0] || !selectedPos[1]) return null;

  return (
    <Marker
      position={selectedPos}
      draggable={true}
      icon={createLeafletPickerPinIcon()}
      eventHandlers={{
        dragend(e) {
          const marker = e.target;
          const pos = marker.getLatLng();
          const lat = parseFloat(pos.lat.toFixed(5));
          const lng = parseFloat(pos.lng.toFixed(5));
          onSelectLocation(lat, lng);
        }
      }}
    >
      <Popup autoPan={false}>
        <div style={{ textAlign: 'center', padding: '0.2rem' }}>
          <strong style={{ fontSize: '0.82rem', color: '#16a34a' }}>Selected Safe Zone</strong>
          <div style={{ fontSize: '0.72rem', color: '#475569', marginTop: '0.15rem' }}>
            Lat: {selectedPos[0].toFixed(5)}, Lon: {selectedPos[1].toFixed(5)}
          </div>
          <div style={{ fontSize: '0.68rem', color: '#64748b', marginTop: '0.1rem' }}>
            (Drag pin or click map to relocate)
          </div>
        </div>
      </Popup>
    </Marker>
  );
};

// Recenter Leaflet helper
const LeafletRecenter = ({ center }) => {
  const map = useMap();
  useEffect(() => {
    if (center && center[0] && center[1]) {
      map.setView(center, 14);
      map.invalidateSize();
    }
  }, [center, map]);
  return null;
};

// --- GOOGLE MAPS LOADER & ICON ---
const createGoogleMarkerIcon = (gMaps) => {
  const svg = `
    <svg width="40" height="52" viewBox="0 0 40 52" xmlns="http://www.w3.org/2000/svg">
      <defs>
        <filter id="shadow" x="-20%" y="-10%" width="140%" height="130%">
          <feDropShadow dx="0" dy="3" stdDeviation="3" flood-color="#000000" flood-opacity="0.45"/>
        </filter>
      </defs>
      <path d="M20 2C10.05 2 2 10.05 2 20c0 14.5 18 30 18 30s18-15.5 18-30c0-9.95-8.05-18-18-18z" 
            fill="#16a34a" stroke="#ffffff" stroke-width="2.5" filter="url(#shadow)"/>
      <circle cx="20" cy="20" r="10" fill="#ffffff"/>
      <text x="20" y="24" font-size="13" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif" font-weight="900" fill="#16a34a">🏠</text>
    </svg>
  `;
  return {
    url: `data:image/svg+xml;charset=UTF-8,${encodeURIComponent(svg)}`,
    scaledSize: gMaps?.Size ? new gMaps.Size(40, 52) : undefined,
    anchor: gMaps?.Point ? new gMaps.Point(20, 50) : undefined
  };
};

export const SafeZoneMapPicker = ({
  initialLat,
  initialLong,
  talukaCenter = [17.534, 73.528],
  talukaName = 'Chiplun',
  onLocationSelect,
  onAddressDetected = null
}) => {
  const [lat, setLat] = useState(initialLat || talukaCenter[0]);
  const [lng, setLng] = useState(initialLong || talukaCenter[1]);

  // Engine selection: 'google' (default with new key) or 'satellite_gis'
  const [mapEngine, setMapEngine] = useState('google');
  const [googleAuthError, setGoogleAuthError] = useState(false);
  const [leafletLayer, setLeafletLayer] = useState('satellite'); // 'satellite' or 'streets'

  const [geocoding, setGeocoding] = useState(false);
  const [detectedAddress, setDetectedAddress] = useState('');

  // Google Maps DOM refs
  const googleMapRef = useRef(null);
  const googleMapInstanceRef = useRef(null);
  const googleMarkerRef = useRef(null);

  // Address geocoding helper
  const performReverseGeocode = useCallback(async (targetLat, targetLng) => {
    try {
      setGeocoding(true);
      const res = await fetch(
        `https://nominatim.openstreetmap.org/reverse?format=json&lat=${targetLat}&lon=${targetLng}&zoom=18&addressdetails=1`,
        { headers: { 'Accept': 'application/json' } }
      );
      if (res.ok) {
        const data = await res.json();
        if (data && data.display_name) {
          const simpleAddr = data.address
            ? [
                data.address.road || data.address.suburb || data.address.neighbourhood,
                data.address.town || data.address.city || data.address.county || talukaName,
                'Maharashtra'
              ]
                .filter(Boolean)
                .join(', ')
            : data.display_name;
          setDetectedAddress(simpleAddr || data.display_name);
          if (onAddressDetected) onAddressDetected(simpleAddr || data.display_name);
        }
      }
    } catch (err) {
      console.warn('Geocoding note:', err);
    } finally {
      setGeocoding(false);
    }
  }, [talukaName, onAddressDetected]);

  // Coordinate change handler
  const handleLocationChange = useCallback((newLat, newLng, panGoogle = false) => {
    const roundedLat = parseFloat(newLat.toFixed(5));
    const roundedLng = parseFloat(newLng.toFixed(5));
    setLat(roundedLat);
    setLng(roundedLng);

    if (googleMarkerRef.current) {
      googleMarkerRef.current.setPosition({ lat: roundedLat, lng: roundedLng });
    }
    if (panGoogle && googleMapInstanceRef.current) {
      googleMapInstanceRef.current.panTo({ lat: roundedLat, lng: roundedLng });
    }

    onLocationSelect(roundedLat, roundedLng);
    performReverseGeocode(roundedLat, roundedLng);
  }, [onLocationSelect, performReverseGeocode]);

  // Catch Google Maps Auth errors (ApiTargetBlockedMapError)
  useEffect(() => {
    window.gm_authFailure = () => {
      console.warn('Google Maps API key is blocked or not authorized for Maps JavaScript API (ApiTargetBlockedMapError). Falling back to High-Res Satellite GIS Engine.');
      setGoogleAuthError(true);
      setMapEngine('satellite_gis');
    };
  }, []);

  // Initialize Google Maps when engine is 'google'
  useEffect(() => {
    if (mapEngine !== 'google' || googleAuthError) return;

    let isMounted = true;

    loadGoogleMaps(GOOGLE_MAPS_API_KEY)
      .then((gMaps) => {
        if (!isMounted || !googleMapRef.current) return;

        const centerCoords = { lat: parseFloat(lat), lng: parseFloat(lng) };

        if (!googleMapInstanceRef.current || !googleMapRef.current.hasChildNodes()) {
          const map = new gMaps.Map(googleMapRef.current, {
            center: centerCoords,
            zoom: 15,
            mapTypeId: gMaps.MapTypeId.HYBRID,
            gestureHandling: 'greedy',
            zoomControl: true,
            streetViewControl: false,
            fullscreenControl: true
          });

          googleMapInstanceRef.current = map;

          const marker = new gMaps.Marker({
            position: centerCoords,
            map: map,
            draggable: true,
            icon: createGoogleMarkerIcon(gMaps),
            animation: gMaps.Animation.DROP,
            title: 'Drag or click to relocate Safe Zone'
          });
          googleMarkerRef.current = marker;

          map.addListener('click', (e) => {
            handleLocationChange(e.latLng.lat(), e.latLng.lng(), true);
          });

          marker.addListener('dragend', () => {
            const pos = marker.getPosition();
            handleLocationChange(pos.lat(), pos.lng(), false);
          });
        } else {
          googleMapInstanceRef.current.panTo(centerCoords);
          if (googleMarkerRef.current) {
            googleMarkerRef.current.setPosition(centerCoords);
          }
        }

        // Trigger resize after modal render
        setTimeout(() => {
          if (isMounted && googleMapInstanceRef.current) {
            gMaps.event.trigger(googleMapInstanceRef.current, 'resize');
            googleMapInstanceRef.current.setCenter(centerCoords);
          }
        }, 150);
      })
      .catch((err) => {
        console.warn('Google Maps initialization note:', err);
      });

    return () => {
      isMounted = false;
    };
  }, [mapEngine, googleAuthError]);

  const centerPos = [lat || talukaCenter[0], lng || talukaCenter[1]];

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '0.55rem', width: '100%' }}>
      {/* Engine Switcher Bar & Selected Coordinates */}
      <div
        style={{
          background: 'linear-gradient(135deg, #f0fdf4 0%, #ecfdf5 100%)',
          border: '1.5px solid #86efac',
          borderRadius: '8px',
          padding: '0.65rem 0.85rem',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexWrap: 'wrap',
          gap: '0.5rem',
          boxShadow: '0 2px 6px rgba(22,163,74,0.08)'
        }}
      >
        <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem' }}>
          <div
            style={{
              background: '#16a34a',
              color: '#ffffff',
              borderRadius: '6px',
              width: '26px',
              height: '26px',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              boxShadow: '0 2px 4px rgba(22,163,74,0.3)'
            }}
          >
            <Crosshair size={15} />
          </div>
          <div>
            <div style={{ fontSize: '0.78rem', fontWeight: '900', color: '#166534', letterSpacing: '0.3px' }}>
              HIGH-RESOLUTION SAFE ZONE LOCATION PICKER
            </div>
            <div style={{ fontSize: '0.7rem', color: '#4b5563' }}>
              Click anywhere on the map or drag the green shelter pin. Fully zoomable down to street & building level.
            </div>
          </div>
        </div>

        {/* Selected Coordinates Chip */}
        <div
          style={{
            background: '#ffffff',
            border: '1.5px solid #bbf7d0',
            borderRadius: '6px',
            padding: '0.3rem 0.65rem',
            textAlign: 'right',
            boxShadow: '0 1px 3px rgba(0,0,0,0.05)'
          }}
        >
          <div style={{ fontSize: '0.62rem', color: '#15803d', fontWeight: '800' }}>
            SELECTED COORDINATES
          </div>
          <div style={{ fontSize: '0.82rem', fontFamily: 'monospace', fontWeight: '900', color: '#0f172a' }}>
            Lat: {lat ? lat.toFixed(5) : '—'} • Lon: {lng ? lng.toFixed(5) : '—'}
          </div>
        </div>
      </div>

      {/* Google API Notice if key blocked */}
      {googleAuthError && (
        <div
          style={{
            background: '#fffbeb',
            border: '1.5px solid #fde68a',
            borderRadius: '6px',
            padding: '0.5rem 0.75rem',
            fontSize: '0.73rem',
            color: '#92400e',
            display: 'flex',
            alignItems: 'flex-start',
            gap: '0.45rem'
          }}
        >
          <AlertTriangle size={15} color="#d97706" style={{ flexShrink: 0, marginTop: '2px' }} />
          <div>
            <strong>Google Maps Notice (ApiTargetBlockedMapError):</strong> Your Google Cloud API key has not enabled the <em>"Maps JavaScript API"</em> in Google Cloud Console.
            <div style={{ marginTop: '0.2rem', color: '#78350f' }}>
              We have automatically activated the <strong>High-Resolution Esri Aerial Satellite Engine</strong> below (requires no billing or API activation and provides crystal-clear zooming to building roofs).
            </div>
          </div>
        </div>
      )}

      {/* Map Mode Selector Bar */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
        {/* Layer Selector for Satellite Engine */}
        {mapEngine === 'satellite_gis' && (
          <div style={{ display: 'flex', gap: '0.35rem', background: '#f1f5f9', padding: '0.25rem', borderRadius: '6px', border: '1px solid #cbd5e1' }}>
            <button
              type="button"
              onClick={() => setLeafletLayer('satellite')}
              style={{
                background: leafletLayer === 'satellite' ? '#16a34a' : 'transparent',
                color: leafletLayer === 'satellite' ? '#ffffff' : '#334155',
                border: 'none',
                padding: '0.25rem 0.6rem',
                borderRadius: '4px',
                fontSize: '0.72rem',
                fontWeight: '800',
                cursor: 'pointer',
                display: 'flex',
                alignItems: 'center',
                gap: '0.25rem'
              }}
            >
              <Globe size={12} />
              <span>Aerial Satellite (Esri)</span>
            </button>
            <button
              type="button"
              onClick={() => setLeafletLayer('streets')}
              style={{
                background: leafletLayer === 'streets' ? '#0284c7' : 'transparent',
                color: leafletLayer === 'streets' ? '#ffffff' : '#334155',
                border: 'none',
                padding: '0.25rem 0.6rem',
                borderRadius: '4px',
                fontSize: '0.72rem',
                fontWeight: '800',
                cursor: 'pointer',
                display: 'flex',
                alignItems: 'center',
                gap: '0.25rem'
              }}
            >
              <Compass size={12} />
              <span>Street Roadmap (OSM)</span>
            </button>
          </div>
        )}

        {/* Engine Switcher */}
        <div style={{ display: 'flex', gap: '0.3rem', marginLeft: 'auto' }}>
          <button
            type="button"
            onClick={() => {
              setGoogleAuthError(false);
              setMapEngine('google');
            }}
            style={{
              background: mapEngine === 'google' ? '#16a34a' : '#f8fafc',
              color: mapEngine === 'google' ? '#ffffff' : '#475569',
              border: mapEngine === 'google' ? '1.5px solid #16a34a' : '1px solid #cbd5e1',
              borderRadius: '6px',
              padding: '0.25rem 0.6rem',
              fontSize: '0.7rem',
              fontWeight: '800',
              cursor: 'pointer'
            }}
          >
            🗺️ Google Maps
          </button>
          <button
            type="button"
            onClick={() => setMapEngine('satellite_gis')}
            style={{
              background: mapEngine === 'satellite_gis' ? '#0f172a' : '#f8fafc',
              color: mapEngine === 'satellite_gis' ? '#ffffff' : '#475569',
              border: '1px solid #cbd5e1',
              borderRadius: '6px',
              padding: '0.25rem 0.6rem',
              fontSize: '0.7rem',
              fontWeight: '800',
              cursor: 'pointer'
            }}
          >
            🛰️ Satellite GIS
          </button>
        </div>
      </div>

      {/* Map Canvas */}
      <div
        style={{
          position: 'relative',
          height: '310px',
          width: '100%',
          borderRadius: '8px',
          overflow: 'hidden',
          border: '2px solid #0f172a',
          boxShadow: '0 4px 12px rgba(15,23,42,0.12)'
        }}
      >
        {/* ENGINE 1: Satellite GIS Leaflet Map with Guaranteed Modal Zoom */}
        {mapEngine === 'satellite_gis' && (
          <MapContainer
            center={centerPos}
            zoom={15}
            minZoom={4}
            maxZoom={19}
            scrollWheelZoom={true}
            style={{ height: '100%', width: '100%' }}
          >
            {leafletLayer === 'satellite' ? (
              <>
                {/* Esri High-Resolution Satellite Imagery */}
                <TileLayer
                  attribution='&copy; <a href="https://www.esri.com/">Esri</a>'
                  url="https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"
                  maxZoom={19}
                />
                {/* Reference Labels Overlay */}
                <TileLayer
                  url="https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}"
                  maxZoom={19}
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
            <LeafletRecenter center={centerPos} />
            <LeafletClickHandler
              selectedPos={[lat, lng]}
              onSelectLocation={(nLat, nLng) => handleLocationChange(nLat, nLng, false)}
            />
          </MapContainer>
        )}

        {/* ENGINE 2: Google Maps Platform Canvas */}
        <div
          ref={googleMapRef}
          style={{
            display: mapEngine === 'google' ? 'block' : 'none',
            position: 'absolute',
            top: 0,
            left: 0,
            height: '100%',
            width: '100%'
          }}
        />

        {/* Floating Sector Badge */}
        <div
          style={{
            position: 'absolute',
            bottom: '10px',
            left: '10px',
            zIndex: 1000,
            background: 'rgba(15,23,42,0.9)',
            backdropFilter: 'blur(4px)',
            color: '#ffffff',
            padding: '0.25rem 0.65rem',
            borderRadius: '6px',
            fontSize: '0.72rem',
            fontWeight: '800',
            display: 'flex',
            alignItems: 'center',
            gap: '0.35rem',
            border: '1px solid rgba(255,255,255,0.15)'
          }}
        >
          <MapPin size={12} color="#4ade80" />
          <span>Sector: {talukaName.toUpperCase()}</span>
        </div>
      </div>

      {/* Geocoded Address Preview */}
      {detectedAddress && (
        <div
          style={{
            fontSize: '0.74rem',
            color: '#166534',
            background: '#dcfce7',
            padding: '0.4rem 0.75rem',
            borderRadius: '6px',
            display: 'flex',
            alignItems: 'center',
            gap: '0.4rem',
            border: '1px solid #86efac'
          }}
        >
          <Check size={14} color="#16a34a" />
          <span>
            Detected Location: <strong>{detectedAddress}</strong>
          </span>
        </div>
      )}

      {geocoding && (
        <div style={{ fontSize: '0.7rem', color: '#64748b', fontStyle: 'italic', display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
          <RefreshCw size={11} className="spin-animation" />
          <span>Resolving address & landmarks for coordinates...</span>
        </div>
      )}
    </div>
  );
};
