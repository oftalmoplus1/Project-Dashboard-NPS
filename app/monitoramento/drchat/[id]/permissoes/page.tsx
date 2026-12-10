import {notFound,redirect} from 'next/navigation';
import {getAuthorizedUser} from '@/lib/server/auth-session';
import {OPERATIONAL_UUID} from '@/lib/drchat-operational-payload';
import DrchatOperationalAcl from '@/components/drchat-operational-acl';
export const dynamic='force-dynamic';
export const runtime='nodejs';
export default async function Page({params}:{params:Promise<{id:string}>}){
 const user=await getAuthorizedUser();
 if(!user)redirect('/login');
 const {id}=await params;
 if(user.role!=='administrador'||!OPERATIONAL_UUID.test(id)||process.env.DRCHAT_OPERATIONAL_PUBLISH_ENABLED!=='true'||process.env.DRCHAT_OPERATIONAL_READ_ENABLED!=='true')notFound();
 return <DrchatOperationalAcl key={id} dashboardId={id}/>;
}
