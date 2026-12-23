import {notFound,redirect} from 'next/navigation';
import {getAuthorizedUser} from '@/lib/server/auth-session';
import {OPERATIONAL_UUID} from '@/lib/drchat-operational-payload';
import {parseDrchatNativeSection} from '@/lib/drchat-native-catalog';
import DrchatOperationalMonitor from '@/components/drchat-operational-monitor';
export const dynamic='force-dynamic';
export const runtime='nodejs';
export default async function Page({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{view?:string|string[]}>}){
 const user=await getAuthorizedUser();
 if(!user)redirect('/login');
 const {id}=await params;
 if(process.env.DRCHAT_OPERATIONAL_READ_ENABLED!=='true'||!OPERATIONAL_UUID.test(id))notFound();
 // Every data request independently checks current role, active version and ACL.
 const section=parseDrchatNativeSection((await searchParams).view);
 return <DrchatOperationalMonitor key={id+':'+(section??'published')} initialSection={section} dashboardId={id} canManagePermissions={user.role==='administrador'}/>;
}
