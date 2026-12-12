import { useState } from 'react';
import {
  Alert,
  Badge,
  Button,
  Group,
  Loader,
  Paper,
  SegmentedControl,
  Stack,
  Table,
  Text,
} from '@mantine/core';
import { useQuery } from '@tanstack/react-query';
import { useNavigate } from 'react-router';
import { paths } from '@/app/paths';
import { pl } from '@/shared/i18n/pl';
import { PageHeader } from '@/shared/ui/PageHeader';
import { CreatePassProductModal } from './CreatePassProductModal';
import { CustomerPassesPanel } from './CustomerPassesPanel';
import { listMakeupPolicies } from './makeupPoliciesApi';
import { MakeupPoliciesPanel } from './MakeupPoliciesPanel';
import { PassProductModal } from './PassProductModal';
import { listPassProducts, listServiceTypes } from './passesApi';

type Filter = 'active' | 'archived' | 'all';

const filterToActive: Record<Filter, boolean | undefined> = {
  active: true,
  archived: false,
  all: undefined,
};

/** Oferta → Cennik karnetów: the passes on sale, their variants and prices. */
export function PassProductsPage() {
  const navigate = useNavigate();
  return (
    <Stack gap={0}>
      <PageHeader title={pl.nav.passProducts} />
      <PassProductsPanel onManagePolicies={() => navigate(paths.makeupPolicies)} />
    </Stack>
  );
}

/** Karnety i rozliczenia → Karnety klientów: passes held by clients, with corrections. */
export function CustomerPassesPage() {
  return (
    <Stack gap={0}>
      <PageHeader title={pl.nav.customerPasses} />
      <CustomerPassesPanel />
    </Stack>
  );
}

/** Oferta → Zasady odrobień. */
export function MakeupPoliciesPage() {
  return (
    <Stack gap={0}>
      <PageHeader title={pl.nav.makeupPolicies} />
      <MakeupPoliciesPanel />
    </Stack>
  );
}

function PassProductsPanel({ onManagePolicies }: { onManagePolicies: () => void }) {
  const [filter, setFilter] = useState<Filter>('active');
  const [creating, setCreating] = useState(false);
  const [selectedId, setSelectedId] = useState<string | null>(null);

  const products = useQuery({
    queryKey: ['pass-products', filter],
    queryFn: () => listPassProducts(filterToActive[filter]),
  });
  const serviceTypes = useQuery({ queryKey: ['service-types'], queryFn: listServiceTypes });
  const makeupPolicies = useQuery({ queryKey: ['makeup-policies'], queryFn: listMakeupPolicies });
  const serviceNames = new Map(
    (serviceTypes.data ?? []).map((service) => [service.id, service.name]),
  );

  return (
    <Stack>
      <Group justify="space-between">
        <SegmentedControl
          value={filter}
          onChange={(value) => setFilter(value as Filter)}
          data={[
            { value: 'active', label: pl.passes.filter.active },
            { value: 'archived', label: pl.passes.filter.archived },
            { value: 'all', label: pl.passes.filter.all },
          ]}
        />
        <Button onClick={() => setCreating(true)}>{pl.passes.add}</Button>
      </Group>
      {products.isPending ? (
        <Loader />
      ) : products.isError ? (
        <Alert color="red">{pl.passes.loadError}</Alert>
      ) : products.data.length === 0 ? (
        <Text c="dimmed">{pl.passes.empty}</Text>
      ) : (
        <Paper withBorder radius="lg" style={{ overflow: 'hidden' }}>
          <Table highlightOnHover>
            <Table.Thead>
              <Table.Tr>
                <Table.Th>{pl.passes.columns.name}</Table.Th>
                <Table.Th>{pl.passes.columns.kind}</Table.Th>
                <Table.Th>{pl.passes.columns.audience}</Table.Th>
                <Table.Th>{pl.passes.columns.services}</Table.Th>
                <Table.Th>{pl.passes.columns.variants}</Table.Th>
                <Table.Th>{pl.passes.columns.makeups}</Table.Th>
                <Table.Th>{pl.passes.columns.status}</Table.Th>
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {products.data.map((product) => (
                <Table.Tr
                  key={product.id}
                  style={{ cursor: 'pointer' }}
                  onClick={() => setSelectedId(product.id)}
                >
                  <Table.Td>{product.name}</Table.Td>
                  <Table.Td>{pl.passes.kinds[product.kind]}</Table.Td>
                  <Table.Td>{pl.passes.audiences[product.audience]}</Table.Td>
                  <Table.Td>
                    {product.serviceTypeIds.map((id) => serviceNames.get(id) ?? id).join(', ')}
                  </Table.Td>
                  <Table.Td>
                    {product.variants.filter((variant) => variant.isActive).length}
                  </Table.Td>
                  <Table.Td>
                    {product.makeupPolicyName ?? (
                      <Text span c="dimmed" size="sm">
                        {pl.passes.form.noMakeups}
                      </Text>
                    )}
                  </Table.Td>
                  <Table.Td>
                    <Badge color={product.isActive ? 'green' : 'gray'} variant="light">
                      {product.isActive ? pl.passes.status.active : pl.passes.status.archived}
                    </Badge>
                  </Table.Td>
                </Table.Tr>
              ))}
            </Table.Tbody>
          </Table>
        </Paper>
      )}
      <CreatePassProductModal
        opened={creating}
        onClose={() => setCreating(false)}
        serviceTypes={serviceTypes.data ?? []}
        makeupPolicies={makeupPolicies.data ?? []}
        onManagePolicies={onManagePolicies}
      />
      <PassProductModal
        product={products.data?.find((product) => product.id === selectedId) ?? null}
        onClose={() => setSelectedId(null)}
        serviceTypes={serviceTypes.data ?? []}
        makeupPolicies={makeupPolicies.data ?? []}
        onManagePolicies={onManagePolicies}
      />
    </Stack>
  );
}
