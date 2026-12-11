import React, { useState } from 'react';
import {
  ShieldCheck, Plus, Edit3, Phone, X,
  Trash2, MapPin, AlertTriangle, Search, CheckCircle2,
  RefreshCw, AlertCircle
} from 'lucide-react';
import { useAuthority } from '../../../context/AuthorityContext';
import { SafeZoneMapPicker } from './SafeZoneMapPicker';

const ZONE_TYPES = [
  'Emergency Shelter',
  'Evacuation Center',
  'Relief Camp',
  'Medical Safe Zone',
  'School Shelter',
  'Community Shelter',
  'Temporary Shelter',
  'Other'
];

const PRIORITIES = ['High', 'Medium', 'Low'];

const STATUSES = ['Active', 'Temporarily Unavailable', 'Closed'];

const AVAILABLE_FACILITIES = [
  'Water',
  'Food',
  'Medical',
  'Toilet',
  'Shelter',
  'Power Generator',
  'Bedding',
  'Ambulance',
  'Childcare / Elderly Care'
];

export const SafePlaceManager = ({
  shelters = [],
  talukas = [],
  selectedTaluka,
  onCreateSafePlace,
  onUpdateSafePlace,
  onUpdateOccupancy,
  onDeleteSafePlace
}) => {
  const { isDistrictAuthority, isTalukaAuthority, currentAuthority } = useAuthority();

  const [isModalOpen, setIsModalOpen] = useState(false);
  const [editingShelter, setEditingShelter] = useState(null);
  const [deleteTarget, setDeleteTarget] = useState(null);

  // Search & Filter state
  const [searchQuery, setSearchQuery] = useState('');
  const [filterStatus, setFilterStatus] = useState('ALL');
  const [filterPriority, setFilterPriority] = useState('ALL');
  const [filterType, setFilterType] = useState('ALL');

  // Submission feedback
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [formError, setFormError] = useState('');
  const [successToast, setSuccessToast] = useState('');

  // Form State
  const [formData, setFormData] = useState({
    name: '',
    description: '',
    taluka: 'Chiplun',
    talukaId: 'chiplun',
    zone_type: 'Emergency Shelter',
    address: '',
    latitude: 17.534,
    longitude: 73.528,
    capacity: 200,
    current_occupancy: 0,
    priority: 'Medium',
    status: 'Active',
    facilities: ['Water', 'Food', 'Medical', 'Toilet', 'Shelter'],
    contact_number: '+91 94220 12345'
  });

  const getTalukaDefaultCoords = (targetTaluka) => {
    const tObj = talukas.find(
      (t) => (t.name || '').toLowerCase() === (targetTaluka || '').toLowerCase() ||
             (t.id || '').toLowerCase() === (targetTaluka || '').toLowerCase()
    );
    return {
      name: tObj ? tObj.name : 'Chiplun',
      id: tObj ? (tObj.id || tObj.name.toLowerCase()) : 'chiplun',
      lat: tObj?.lat || 17.534,
      lng: tObj?.long || 73.528
    };
  };

  const openCreateModal = () => {
    setEditingShelter(null);
    setFormError('');
    const targetTaluka = isTalukaAuthority()
      ? currentAuthority.talukaId
      : (selectedTaluka === 'all' ? 'Chiplun' : (selectedTaluka || 'Chiplun'));
    const tInfo = getTalukaDefaultCoords(targetTaluka);

    setFormData({
      name: '',
      description: '',
      taluka: tInfo.name,
      talukaId: tInfo.id,
      zone_type: 'Emergency Shelter',
      address: '',
      latitude: tInfo.lat,
      longitude: tInfo.lng,
      capacity: 200,
      current_occupancy: 0,
      priority: 'High',
      status: 'Active',
      facilities: ['Water', 'Food', 'Medical', 'Toilet', 'Shelter', 'Power Generator'],
      contact_number: '+91 94220 12345'
    });
    setIsModalOpen(true);
  };

  const openEditModal = (shelter) => {
    setEditingShelter(shelter);
    setFormError('');
    const tInfo = getTalukaDefaultCoords(shelter.taluka || shelter.talukaId);

    setFormData({
      name: shelter.name || '',
      description: shelter.description || '',
      taluka: shelter.taluka || tInfo.name,
      talukaId: shelter.talukaId || tInfo.id,
      zone_type: shelter.zone_type || shelter.type || 'Emergency Shelter',
      address: shelter.address || '',
      latitude: parseFloat(shelter.latitude ?? shelter.lat ?? tInfo.lat),
      longitude: parseFloat(shelter.longitude ?? shelter.long ?? tInfo.lng),
      capacity: shelter.capacity ?? shelter.total_capacity ?? 200,
      current_occupancy: shelter.current_occupancy ?? shelter.occupied_beds ?? 0,
      priority: shelter.priority || 'Medium',
      status: shelter.status || 'Active',
      facilities: Array.isArray(shelter.facilities) && shelter.facilities.length > 0
        ? shelter.facilities
        : ['Water', 'Food', 'Medical', 'Shelter'],
      contact_number: shelter.contact_number || shelter.emergency_contact || shelter.contact || '+91 94220 12345'
    });
    setIsModalOpen(true);
  };

  const handleFacilityToggle = (facility) => {
    setFormData((prev) => {
      const exists = prev.facilities.includes(facility);
      return {
        ...prev,
        facilities: exists
          ? prev.facilities.filter((f) => f !== facility)
          : [...prev.facilities, facility]
      };
    });
  };

  const handleLocationSelected = (lat, lng) => {
    setFormData((prev) => ({
      ...prev,
      latitude: lat,
      longitude: lng
    }));
  };

  const handleAddressDetected = (addr) => {
    if (!formData.address || formData.address.trim() === '') {
      setFormData((prev) => ({
        ...prev,
        address: addr
      }));
    }
  };

  const handleTalukaChange = (newTalukaId) => {
    const tInfo = getTalukaDefaultCoords(newTalukaId);
    setFormData((prev) => ({
      ...prev,
      taluka: tInfo.name,
      talukaId: tInfo.id,
      latitude: tInfo.lat,
      longitude: tInfo.lng
    }));
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setFormError('');

    // Field Validations
    if (!formData.name.trim()) {
      setFormError('Safe Zone Name is required.');
      return;
    }
    if (!formData.zone_type) {
      setFormError('Zone Type is required.');
      return;
    }
    if (!formData.latitude || !formData.longitude || (formData.latitude === 0 && formData.longitude === 0)) {
      setFormError('Please select the Safe Zone location on the map.');
      return;
    }

    const cap = parseInt(formData.capacity, 10);
    if (isNaN(cap) || cap <= 0) {
      setFormError('Capacity must be a valid positive number.');
      return;
    }

    const occ = parseInt(formData.current_occupancy, 10);
    if (isNaN(occ) || occ < 0) {
      setFormError('Occupancy cannot be a negative number.');
      return;
    }
    if (occ > cap) {
      setFormError(`Current occupancy (${occ}) cannot exceed total capacity (${cap}).`);
      return;
    }

    const payload = {
      name: formData.name.trim(),
      description: formData.description.trim(),
      zone_type: formData.zone_type,
      type: formData.zone_type,
      taluka: formData.taluka,
      talukaId: formData.talukaId,
      address: formData.address.trim(),
      latitude: parseFloat(formData.latitude),
      longitude: parseFloat(formData.longitude),
      lat: parseFloat(formData.latitude),
      long: parseFloat(formData.longitude),
      capacity: cap,
      total_capacity: cap,
      current_occupancy: occ,
      occupied_beds: occ,
      available_beds: Math.max(0, cap - occ),
      priority: formData.priority,
      status: formData.status,
      facilities: formData.facilities,
      contact_number: formData.contact_number.trim(),
      emergency_contact: formData.contact_number.trim(),
      contact: formData.contact_number.trim(),
      has_medical: formData.facilities.some((f) => /medical/i.test(f)),
      has_food_water: formData.facilities.some((f) => /food|water/i.test(f)),
      has_power_backup: formData.facilities.some((f) => /power|generator/i.test(f))
    };

    setIsSubmitting(true);
    try {
      if (editingShelter) {
        await onUpdateSafePlace(editingShelter.id, payload);
        showToast('Safe Zone updated successfully in Supabase.');
      } else {
        await onCreateSafePlace(payload);
        showToast('Safe Zone created successfully in Supabase.');
      }
      setIsModalOpen(false);
    } catch (err) {
      console.error('Safe Zone submit error:', err);
      setFormError(err.message || 'Failed to save Safe Zone. Please check Supabase configuration.');
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleConfirmDelete = async () => {
    if (!deleteTarget) return;
    setIsSubmitting(true);
    try {
      if (onDeleteSafePlace) {
        await onDeleteSafePlace(deleteTarget.id);
        showToast(`Safe Zone "${deleteTarget.name}" deleted successfully.`);
      }
      setDeleteTarget(null);
    } catch (err) {
      console.error('Delete Safe Zone error:', err);
      showToast(err.message || 'Failed to delete safe zone from Supabase.', 'error');
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleQuickStatusToggle = async (shelter) => {
    const nextStatus = shelter.status === 'Active' ? 'Temporarily Unavailable' : 'Active';
    try {
      await onUpdateSafePlace(shelter.id, { status: nextStatus });
      showToast(`Status updated to ${nextStatus}.`);
    } catch (err) {
      showToast('Failed to update status in Supabase.', 'error');
    }
  };

  const handleOccupancyDelta = async (shelter, delta) => {
    try {
      await onUpdateOccupancy(shelter.id, delta);
      const sign = delta > 0 ? `+${delta}` : `${delta}`;
      showToast(`Occupancy updated for "${shelter.name}": ${sign} beds.`);
    } catch (err) {
      console.error('Occupancy error:', err);
      showToast('Failed to update occupancy in Supabase.', 'error');
    }
  };

  const showToast = (msg, type = 'success') => {
    setSuccessToast({ msg, type });
    setTimeout(() => setSuccessToast(null), 4000);
  };

  // Filtered List
  const filteredShelters = shelters.filter((s) => {
    if (searchQuery.trim()) {
      const q = searchQuery.toLowerCase();
      const matchName = (s.name || '').toLowerCase().includes(q);
      const matchAddr = (s.address || '').toLowerCase().includes(q);
      const matchTaluka = (s.taluka || '').toLowerCase().includes(q);
      if (!matchName && !matchAddr && !matchTaluka) return false;
    }
    if (filterStatus !== 'ALL') {
      if ((s.status || 'Active').toLowerCase() !== filterStatus.toLowerCase()) return false;
    }
    if (filterPriority !== 'ALL') {
      if ((s.priority || 'Medium').toLowerCase() !== filterPriority.toLowerCase()) return false;
    }
    if (filterType !== 'ALL') {
      const zType = s.zone_type || s.type || '';
      if (zType.toLowerCase() !== filterType.toLowerCase()) return false;
    }
    return true;
  });

  return (
    <div className="auth-panel-card" style={{ position: 'relative' }}>
      {/* Toast Notification */}
      {successToast && (
        <div
          style={{
            position: 'fixed',
            bottom: '24px',
            right: '24px',
            zIndex: 99999,
            background: successToast.type === 'error' ? '#ef4444' : '#16a34a',
            color: '#ffffff',
            padding: '0.75rem 1.25rem',
            borderRadius: '8px',
            boxShadow: '0 4px 14px rgba(0,0,0,0.25)',
            display: 'flex',
            alignItems: 'center',
            gap: '0.5rem',
            fontSize: '0.85rem',
            fontWeight: '800'
          }}
        >
          {successToast.type === 'error' ? <AlertCircle size={18} /> : <CheckCircle2 size={18} />}
          <span>{successToast.msg}</span>
        </div>
      )}

      {/* Header Bar */}
      <div
        className="auth-panel-header"
        style={{
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexWrap: 'wrap',
          gap: '0.75rem'
        }}
      >
        <div>
          <h2 className="auth-panel-title" style={{ display: 'flex', alignItems: 'center', gap: '0.5rem' }}>
            <ShieldCheck color="#16a34a" size={24} />
            Safe Zone & Relief Shelter Command
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            {isDistrictAuthority()
              ? 'District-wide safe shelter administration across all 9 Talukas. Dynamic Supabase sync with Citizen Map.'
              : `Designated safe zones within ${currentAuthority?.jurisdiction || 'your Taluka'}.`}
          </p>
        </div>

        <button
          onClick={openCreateModal}
          style={{
            background: '#16a34a',
            color: '#ffffff',
            border: 'none',
            borderRadius: '6px',
            padding: '0.55rem 1.1rem',
            fontSize: '0.82rem',
            fontWeight: '800',
            cursor: 'pointer',
            display: 'flex',
            alignItems: 'center',
            gap: '0.4rem',
            boxShadow: '0 2px 6px rgba(22,163,74,0.3)',
            transition: 'all 0.2s ease'
          }}
        >
          <Plus size={16} />
          <span>CREATE SAFE ZONE</span>
        </button>
      </div>

      {/* Search & Filter Strip */}
      <div
        style={{
          background: '#f8fafc',
          border: '1px solid #e2e8f0',
          borderRadius: '8px',
          padding: '0.75rem',
          marginTop: '1rem',
          display: 'flex',
          flexWrap: 'wrap',
          alignItems: 'center',
          gap: '0.6rem'
        }}
      >
        {/* Search Input */}
        <div style={{ position: 'relative', flex: '1 1 200px' }}>
          <Search size={14} color="#64748b" style={{ position: 'absolute', left: '10px', top: '50%', transform: 'translateY(-50%)' }} />
          <input
            type="text"
            placeholder="Search safe zones by name, address, or taluka..."
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            style={{
              width: '100%',
              padding: '0.45rem 0.6rem 0.45rem 2rem',
              fontSize: '0.8rem',
              border: '1.5px solid #cbd5e1',
              borderRadius: '6px',
              outline: 'none'
            }}
          />
        </div>

        {/* Filter Status */}
        <select
          value={filterStatus}
          onChange={(e) => setFilterStatus(e.target.value)}
          style={{ padding: '0.45rem 0.6rem', fontSize: '0.78rem', fontWeight: '700', border: '1.5px solid #cbd5e1', borderRadius: '6px', background: '#fff' }}
        >
          <option value="ALL">Status: All</option>
          <option value="Active">Status: Active</option>
          <option value="Temporarily Unavailable">Status: Temporarily Unavailable</option>
          <option value="Closed">Status: Closed</option>
        </select>

        {/* Filter Priority */}
        <select
          value={filterPriority}
          onChange={(e) => setFilterPriority(e.target.value)}
          style={{ padding: '0.45rem 0.6rem', fontSize: '0.78rem', fontWeight: '700', border: '1.5px solid #cbd5e1', borderRadius: '6px', background: '#fff' }}
        >
          <option value="ALL">Priority: All</option>
          <option value="High">Priority: High</option>
          <option value="Medium">Priority: Medium</option>
          <option value="Low">Priority: Low</option>
        </select>

        {/* Filter Zone Type */}
        <select
          value={filterType}
          onChange={(e) => setFilterType(e.target.value)}
          style={{ padding: '0.45rem 0.6rem', fontSize: '0.78rem', fontWeight: '700', border: '1.5px solid #cbd5e1', borderRadius: '6px', background: '#fff' }}
        >
          <option value="ALL">Type: All</option>
          {ZONE_TYPES.map((t) => (
            <option key={t} value={t}>{t}</option>
          ))}
        </select>

        <span style={{ fontSize: '0.75rem', color: '#64748b', marginLeft: 'auto', fontWeight: '700' }}>
          Showing {filteredShelters.length} of {shelters.length} Safe Zones
        </span>
      </div>

      {/* Shelters Grid */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(320px, 1fr))', gap: '1rem', marginTop: '1.25rem' }}>
        {filteredShelters.length === 0 ? (
          <div style={{ gridColumn: '1 / -1', padding: '3rem', textAlign: 'center', background: '#f8fafc', borderRadius: '8px', border: '1.5px dashed #cbd5e1' }}>
            <ShieldCheck size={40} color="#94a3b8" style={{ margin: '0 auto 0.6rem auto' }} />
            <p style={{ fontWeight: '800', color: '#334155', fontSize: '1rem' }}>No Safe Zones have been created yet.</p>
            <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.3rem' }}>
              Click <strong>"CREATE SAFE ZONE"</strong> to designate an emergency relief shelter with map coordinates.
            </p>
          </div>
        ) : (
          filteredShelters.map((s) => {
            const totalCap = s.capacity || s.total_capacity || 100;
            const occ = s.current_occupancy ?? s.occupied_beds ?? 0;
            const avail = s.available_beds ?? Math.max(0, totalCap - occ);
            const occPercent = Math.round((occ / totalCap) * 100);
            const isFull = occ >= totalCap || s.status === 'Full';
            const isActive = s.status === 'Active' || s.status === 'ACTIVE';
            const isTempUnavailable = s.status === 'Temporarily Unavailable' || s.status === 'TEMPORARILY_CLOSED';
            const isClosed = s.status === 'Closed' || s.status === 'CLOSED';

            let statusBg = '#dcfce7';
            let statusColor = '#166534';
            let borderAccent = '#16a34a';

            if (isFull) {
              statusBg = '#fee2e2';
              statusColor = '#991b1b';
              borderAccent = '#ef4444';
            } else if (isTempUnavailable) {
              statusBg = '#fef3c7';
              statusColor = '#92400e';
              borderAccent = '#f59e0b';
            } else if (isClosed) {
              statusBg = '#f1f5f9';
              statusColor = '#475569';
              borderAccent = '#94a3b8';
            }

            return (
              <div
                key={s.id}
                style={{
                  background: '#ffffff',
                  border: '1.5px solid #cbd5e1',
                  borderRadius: '8px',
                  padding: '1.1rem',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: '0.75rem',
                  boxShadow: '0 2px 6px rgba(0,0,0,0.03)',
                  borderLeft: `5px solid ${borderAccent}`,
                  position: 'relative'
                }}
              >
                {/* Header Strip */}
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '0.5rem' }}>
                  <div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '0.35rem', flexWrap: 'wrap' }}>
                      <span style={{ fontSize: '0.68rem', fontFamily: 'var(--font-mono)', color: '#0284c7', fontWeight: '800', background: '#e0f2fe', padding: '0.15rem 0.45rem', borderRadius: '4px' }}>
                        {(s.taluka || 'Ratnagiri').toUpperCase()}
                      </span>
                      <span style={{ fontSize: '0.65rem', fontWeight: '800', background: '#f1f5f9', color: '#475569', padding: '0.15rem 0.4rem', borderRadius: '4px' }}>
                        {s.zone_type || s.type || 'Relief Shelter'}
                      </span>
                      {s.priority === 'High' && (
                        <span style={{ fontSize: '0.65rem', fontWeight: '800', background: '#fee2e2', color: '#991b1b', padding: '0.15rem 0.4rem', borderRadius: '4px' }}>
                          ⚡ HIGH PRIORITY
                        </span>
                      )}
                    </div>

                    <h3 style={{ fontSize: '1.05rem', fontWeight: '800', color: '#0f172a', marginTop: '0.35rem', lineHeight: '1.3' }}>
                      {s.name}
                    </h3>
                    <p style={{ fontSize: '0.75rem', color: '#64748b', marginTop: '0.2rem', display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
                      <MapPin size={12} color="#0284c7" />
                      <span>{s.address || 'Location registered via GIS pin'}</span>
                    </p>
                  </div>

                  <span
                    style={{
                      fontSize: '0.68rem',
                      fontWeight: '800',
                      padding: '0.2rem 0.5rem',
                      borderRadius: '4px',
                      background: statusBg,
                      color: statusColor,
                      whiteSpace: 'nowrap'
                    }}
                  >
                    {s.status || (isFull ? 'Full' : 'Active')}
                  </span>
                </div>

                {/* Coordinates Pin Info */}
                <div style={{ fontSize: '0.7rem', color: '#475569', background: '#f8fafc', padding: '0.35rem 0.55rem', borderRadius: '4px', display: 'flex', justifyContent: 'space-between', border: '1px solid #e2e8f0' }}>
                  <span>📍 GIS Coordinates:</span>
                  <span style={{ fontFamily: 'monospace', fontWeight: '700', color: '#0f172a' }}>
                    {s.latitude ? Number(s.latitude).toFixed(4) : (s.lat ? Number(s.lat).toFixed(4) : '—')}, {s.longitude ? Number(s.longitude).toFixed(4) : (s.long ? Number(s.long).toFixed(4) : '—')}
                  </span>
                </div>

                {/* Capacity Progress */}
                <div style={{ background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: '6px', padding: '0.65rem' }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.75rem', fontWeight: '700', color: '#334155' }}>
                    <span>Bed Occupancy:</span>
                    <span><strong>{occ}</strong> / {totalCap} beds ({occPercent}%)</span>
                  </div>
                  <div style={{ background: '#e2e8f0', height: '7px', borderRadius: '4px', marginTop: '0.35rem', overflow: 'hidden' }}>
                    <div
                      style={{
                        background: isFull ? '#ef4444' : (occPercent > 75 ? '#f59e0b' : '#16a34a'),
                        width: `${Math.min(100, occPercent)}%`,
                        height: '100%',
                        transition: 'width 0.3s ease'
                      }}
                    />
                  </div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.7rem', color: '#64748b', marginTop: '0.3rem' }}>
                    <span>Available Capacity:</span>
                    <span style={{ fontWeight: '800', color: avail > 0 ? '#16a34a' : '#dc2626' }}>{avail} beds</span>
                  </div>
                </div>

                {/* Facilities Badges */}
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.3rem' }}>
                  {(Array.isArray(s.facilities) ? s.facilities : []).map((fac) => (
                    <span
                      key={fac}
                      style={{
                        fontSize: '0.65rem',
                        background: '#f1f5f9',
                        color: '#334155',
                        border: '1px solid #cbd5e1',
                        padding: '0.15rem 0.4rem',
                        borderRadius: '4px',
                        fontWeight: '700'
                      }}
                    >
                      ✓ {fac}
                    </span>
                  ))}
                </div>

                {/* Emergency Contact */}
                <div style={{ fontSize: '0.73rem', color: '#334155', display: 'flex', alignItems: 'center', gap: '0.35rem' }}>
                  <Phone size={12} color="#0284c7" />
                  <span>Contact: <strong>{s.contact_number || s.emergency_contact || s.contact || 'N/A'}</strong></span>
                </div>

                {/* Action Buttons */}
                <div style={{ display: 'flex', gap: '0.4rem', marginTop: 'auto', paddingTop: '0.6rem', borderTop: '1px solid #f1f5f9', flexWrap: 'wrap' }}>
                  <button
                    onClick={() => handleOccupancyDelta(s, 5)}
                    style={{ flex: '1 1 50px', background: '#f1f5f9', border: '1px solid #cbd5e1', borderRadius: '4px', padding: '0.35rem', fontSize: '0.72rem', fontWeight: '700', cursor: 'pointer' }}
                    title="Admit 5 victims"
                  >
                    +5 Beds
                  </button>
                  <button
                    onClick={() => handleOccupancyDelta(s, -5)}
                    style={{ flex: '1 1 50px', background: '#f1f5f9', border: '1px solid #cbd5e1', borderRadius: '4px', padding: '0.35rem', fontSize: '0.72rem', fontWeight: '700', cursor: 'pointer' }}
                    title="Discharge 5 victims"
                  >
                    -5 Beds
                  </button>
                  <button
                    onClick={() => openEditModal(s)}
                    style={{ background: '#0284c7', color: '#ffffff', border: 'none', borderRadius: '4px', padding: '0.35rem 0.65rem', fontSize: '0.72rem', fontWeight: '700', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.2rem' }}
                  >
                    <Edit3 size={12} /> Edit
                  </button>
                  <button
                    onClick={() => handleQuickStatusToggle(s)}
                    style={{
                      background: isActive ? '#fef2f2' : '#f0fdf4',
                      color: isActive ? '#dc2626' : '#16a34a',
                      border: `1px solid ${isActive ? '#fca5a5' : '#86efac'}`,
                      borderRadius: '4px',
                      padding: '0.35rem 0.55rem',
                      fontSize: '0.72rem',
                      fontWeight: '700',
                      cursor: 'pointer'
                    }}
                  >
                    {isActive ? 'Pause' : 'Activate'}
                  </button>
                  <button
                    onClick={() => setDeleteTarget(s)}
                    style={{ background: '#fee2e2', color: '#dc2626', border: '1px solid #fca5a5', borderRadius: '4px', padding: '0.35rem 0.55rem', fontSize: '0.72rem', fontWeight: '700', cursor: 'pointer' }}
                    title="Delete Safe Zone"
                  >
                    <Trash2 size={12} />
                  </button>
                </div>
              </div>
            );
          })
        )}
      </div>

      {/* CREATE / EDIT MODAL */}
      {isModalOpen && (
        <div className="modal-overlay" onClick={() => !isSubmitting && setIsModalOpen(false)}>
          <div
            className="modal-content-card"
            onClick={(e) => e.stopPropagation()}
            style={{ maxWidth: '640px', maxHeight: '90vh', overflowY: 'auto' }}
          >
            <div className="modal-header">
              <h3 style={{ fontSize: '1.2rem', fontWeight: '800', color: '#0f172a', display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
                <ShieldCheck color="#16a34a" size={22} />
                {editingShelter ? `Edit Safe Zone (${editingShelter.name})` : 'Create Designated Safe Zone'}
              </h3>
              <button
                className="modal-close-btn"
                disabled={isSubmitting}
                onClick={() => setIsModalOpen(false)}
              >
                <X size={20} />
              </button>
            </div>

            {formError && (
              <div
                style={{
                  background: '#fef2f2',
                  border: '1.5px solid #f87171',
                  borderRadius: '6px',
                  padding: '0.65rem 0.85rem',
                  color: '#991b1b',
                  fontSize: '0.8rem',
                  fontWeight: '700',
                  marginTop: '0.75rem',
                  display: 'flex',
                  alignItems: 'center',
                  gap: '0.4rem'
                }}
              >
                <AlertCircle size={16} />
                <span>{formError}</span>
              </div>
            )}

            <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '1rem', marginTop: '1rem' }}>
              {/* SECTION 1: BASIC INFORMATION & JURISDICTION */}
              <div style={{ border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', background: '#fafaf9' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#166534', letterSpacing: '0.5px', display: 'block', marginBottom: '0.6rem' }}>
                  SECTION 1: BASIC INFORMATION & JURISDICTION
                </span>

                {/* Name */}
                <div style={{ marginBottom: '0.65rem' }}>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                    Safe Zone Name: *
                  </label>
                  <input
                    type="text"
                    required
                    placeholder="e.g. Chiplun Municipal High School Disaster Wing"
                    value={formData.name}
                    onChange={(e) => setFormData({ ...formData, name: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                  />
                </div>

                {/* Zone Type & Priority */}
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.75rem', marginBottom: '0.65rem' }}>
                  <div>
                    <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                      Zone Type: *
                    </label>
                    <select
                      value={formData.zone_type}
                      onChange={(e) => setFormData({ ...formData, zone_type: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                    >
                      {ZONE_TYPES.map((type) => (
                        <option key={type} value={type}>{type}</option>
                      ))}
                    </select>
                  </div>

                  <div>
                    <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                      Priority Level:
                    </label>
                    <select
                      value={formData.priority}
                      onChange={(e) => setFormData({ ...formData, priority: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                    >
                      {PRIORITIES.map((p) => (
                        <option key={p} value={p}>{p} Priority</option>
                      ))}
                    </select>
                  </div>
                </div>

                {/* Taluka Jurisdiction & Status */}
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.75rem' }}>
                  <div>
                    <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                      Taluka Jurisdiction: *
                    </label>
                    <select
                      disabled={isTalukaAuthority()}
                      value={formData.talukaId}
                      onChange={(e) => handleTalukaChange(e.target.value)}
                      style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                    >
                      {talukas.map((t) => (
                        <option key={t.id || t.name} value={t.id || t.name.toLowerCase()}>
                          {t.name} Taluka
                        </option>
                      ))}
                    </select>
                  </div>

                  <div>
                    <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                      Operational Status:
                    </label>
                    <select
                      value={formData.status}
                      onChange={(e) => setFormData({ ...formData, status: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                    >
                      {STATUSES.map((st) => (
                        <option key={st} value={st}>{st}</option>
                      ))}
                    </select>
                  </div>
                </div>
              </div>

              {/* SECTION 2: MAP LOCATION & ADDRESS */}
              <div style={{ border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', background: '#fafaf9' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#0284c7', letterSpacing: '0.5px', display: 'block', marginBottom: '0.6rem' }}>
                  SECTION 2: MAP LOCATION & ADDRESS
                </span>

                <div style={{ marginBottom: '0.75rem' }}>
                  <label style={{ fontSize: '0.75rem', fontWeight: '800', color: '#166534', display: 'flex', alignItems: 'center', gap: '0.35rem', marginBottom: '0.35rem' }}>
                    <MapPin size={14} color="#16a34a" />
                    Select Safe Zone Location on Map: *
                  </label>
                  <SafeZoneMapPicker
                    initialLat={formData.latitude}
                    initialLong={formData.longitude}
                    talukaName={formData.taluka}
                    talukaCenter={[formData.latitude || 17.534, formData.longitude || 73.528]}
                    onLocationSelect={handleLocationSelected}
                    onAddressDetected={handleAddressDetected}
                  />
                </div>

                <div>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                    Address & Landmarks:
                  </label>
                  <input
                    type="text"
                    placeholder="Street, Landmark, Ward / Village"
                    value={formData.address}
                    onChange={(e) => setFormData({ ...formData, address: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                  />
                </div>
              </div>

              {/* SECTION 3: CAPACITY & RECEPTION METRICS */}
              <div style={{ border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', background: '#fafaf9' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#b45309', letterSpacing: '0.5px', display: 'block', marginBottom: '0.6rem' }}>
                  SECTION 3: CAPACITY & RECEPTION METRICS
                </span>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.75rem', marginBottom: '0.65rem' }}>
                  <div>
                    <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                      Total Bed Capacity: *
                    </label>
                    <input
                      type="number"
                      min="1"
                      max="10000"
                      required
                      value={formData.capacity}
                      onChange={(e) => setFormData({ ...formData, capacity: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                    />
                  </div>

                  <div>
                    <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                      Current Occupancy (Victims):
                    </label>
                    <input
                      type="number"
                      min="0"
                      max={formData.capacity}
                      value={formData.current_occupancy}
                      onChange={(e) => setFormData({ ...formData, current_occupancy: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                    />
                  </div>
                </div>

                <div>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                    Operational & Structural Notes:
                  </label>
                  <textarea
                    rows="2"
                    placeholder="Elevated RCC structure, flood-free access road, generator backup available..."
                    value={formData.description}
                    onChange={(e) => setFormData({ ...formData, description: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.82rem', resize: 'vertical', background: '#fff' }}
                  />
                </div>
              </div>

              {/* SECTION 4: CONTACT & SUPPORT FACILITIES */}
              <div style={{ border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', background: '#fafaf9' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#6366f1', letterSpacing: '0.5px', display: 'block', marginBottom: '0.6rem' }}>
                  SECTION 4: CONTACT & SUPPORT FACILITIES
                </span>

                <div style={{ marginBottom: '0.75rem' }}>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                    Emergency Contact Officer / Phone:
                  </label>
                  <input
                    type="text"
                    placeholder="Officer Name / Helpline (+91 ...)"
                    value={formData.contact_number}
                    onChange={(e) => setFormData({ ...formData, contact_number: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', background: '#fff' }}
                  />
                </div>

                <div>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.35rem' }}>
                    Available Facilities & Services:
                  </label>
                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.4rem', background: '#ffffff', padding: '0.65rem', borderRadius: '6px', border: '1px solid #e2e8f0' }}>
                    {AVAILABLE_FACILITIES.map((fac) => {
                      const isSelected = formData.facilities.includes(fac);
                      return (
                        <button
                          key={fac}
                          type="button"
                          onClick={() => handleFacilityToggle(fac)}
                          style={{
                            fontSize: '0.72rem',
                            fontWeight: '700',
                            padding: '0.25rem 0.55rem',
                            borderRadius: '4px',
                            border: isSelected ? '1.5px solid #16a34a' : '1px solid #cbd5e1',
                            background: isSelected ? '#dcfce7' : '#ffffff',
                            color: isSelected ? '#166534' : '#475569',
                            cursor: 'pointer',
                            display: 'flex',
                            alignItems: 'center',
                            gap: '0.25rem'
                          }}
                        >
                          {isSelected ? '✓' : '+'} {fac}
                        </button>
                      );
                    })}
                  </div>
                </div>
              </div>

              {/* Modal Action Buttons */}
              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.5rem', marginTop: '0.5rem' }}>
                <button
                  type="button"
                  disabled={isSubmitting}
                  onClick={() => setIsModalOpen(false)}
                  style={{ padding: '0.55rem 1rem', background: '#f1f5f9', border: '1px solid #cbd5e1', borderRadius: '6px', fontWeight: '700', fontSize: '0.8rem', cursor: 'pointer' }}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={isSubmitting}
                  style={{
                    padding: '0.55rem 1.3rem',
                    background: isSubmitting ? '#94a3b8' : '#16a34a',
                    color: '#ffffff',
                    border: 'none',
                    borderRadius: '6px',
                    fontWeight: '800',
                    fontSize: '0.82rem',
                    cursor: isSubmitting ? 'not-allowed' : 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    gap: '0.4rem',
                    boxShadow: '0 2px 6px rgba(22,163,74,0.3)'
                  }}
                >
                  {isSubmitting ? (
                    <>
                      <RefreshCw size={14} className="spin-animation" />
                      <span>Saving to Supabase...</span>
                    </>
                  ) : (
                    <span>{editingShelter ? 'SAVE CHANGES' : 'CREATE SAFE ZONE'}</span>
                  )}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* DELETE CONFIRMATION MODAL */}
      {deleteTarget && (
        <div className="modal-overlay" onClick={() => !isSubmitting && setDeleteTarget(null)}>
          <div
            className="modal-content-card"
            onClick={(e) => e.stopPropagation()}
            style={{ maxWidth: '440px', textAlign: 'center', padding: '1.75rem' }}
          >
            <div style={{ width: '48px', height: '48px', borderRadius: '50%', background: '#fee2e2', color: '#dc2626', display: 'flex', alignItems: 'center', justifyContent: 'center', margin: '0 auto 1rem auto' }}>
              <AlertTriangle size={26} />
            </div>
            <h3 style={{ fontSize: '1.15rem', fontWeight: '800', color: '#0f172a' }}>
              Delete Safe Zone?
            </h3>
            <p style={{ fontSize: '0.82rem', color: '#64748b', marginTop: '0.5rem', lineHeight: '1.4' }}>
              Are you sure you want to permanently delete <strong>{deleteTarget.name}</strong> from the database? This action cannot be undone.
            </p>

            <div style={{ display: 'flex', justifyContent: 'center', gap: '0.75rem', marginTop: '1.25rem' }}>
              <button
                disabled={isSubmitting}
                onClick={() => setDeleteTarget(null)}
                style={{ padding: '0.5rem 1.1rem', background: '#f1f5f9', border: '1px solid #cbd5e1', borderRadius: '6px', fontWeight: '700', fontSize: '0.82rem', cursor: 'pointer' }}
              >
                Cancel
              </button>
              <button
                disabled={isSubmitting}
                onClick={handleConfirmDelete}
                style={{
                  padding: '0.5rem 1.25rem',
                  background: isSubmitting ? '#94a3b8' : '#dc2626',
                  color: '#ffffff',
                  border: 'none',
                  borderRadius: '6px',
                  fontWeight: '800',
                  fontSize: '0.82rem',
                  cursor: isSubmitting ? 'not-allowed' : 'pointer'
                }}
              >
                {isSubmitting ? 'Deleting...' : 'Yes, Delete Safe Zone'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
